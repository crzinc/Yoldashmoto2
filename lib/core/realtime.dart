import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend.dart';
import 'engine.dart';
import 'geo.dart';
import 'models.dart';
import 'notify.dart';
import 'push.dart';
import 'repo.dart';
import 'services.dart';
import 'store.dart';

/// Live session: restores state after (re)start and keeps it in sync.
///
/// - start(): GPS, crash detection, offline flush, restore my SOS / order /
///   mechanic job, load nearby SOS, subscribe to Realtime.
/// - sos_events INSERT/UPDATE → nearby feed (+ loud push within radius).
/// - sos_responders INSERT → responder count (+ push to the sender).
/// - mechanic_orders INSERT → mechanic inbox (+ loud push when online).
/// - mechanic_orders UPDATE → rider's order / mechanic's job state.
///
/// Row parsing is best-effort: malformed payloads are skipped.
class LiveSync {
  final Ref ref;
  RealtimeChannel? _ch;
  bool _running = false;
  Timer? _poll;
  ProviderSubscription<bool>? _crashToggle;

  /// Reloads the nearby SOS feed when my area or radius changes.
  final _feedWatch = <ProviderSubscription<Object>>[];

  /// Orders I dropped myself: no "new order" alert when they search again.
  final _dropped = <String>{};

  LiveSync(this.ref);

  void droppedOrder(String id) => _dropped.add(id);

  Future<void> start() async {
    if (_running) return;
    _running = true;
    unawaited(_startSensors());
    unawaited(registerPushToken());
    await refreshAll();
    _subscribe();
    // The first load often runs before the GPS fix (around the city center).
    void reload(_, __) => unawaited(ref.read(sosFeedProvider.notifier).load());
    _feedWatch
      ..add(ref.listen<LatLng>(coarseLocationProvider, reload))
      ..add(ref.listen<double>(settingsProvider.select((s) => s.sosRadiusKm), reload));
    // Safety net when a websocket silently drops (mobile networks).
    _poll = Timer.periodic(const Duration(seconds: 90), (_) => refreshAll());
  }

  /// GPS first (it asks for permission), then crash detection — which runs
  /// a background location service, so only while the rider has it on.
  Future<void> _startSensors() async {
    await ref.read(locationServiceProvider).start();
    final crash = ref.read(crashServiceProvider);
    if (!_running) return;
    if (ref.read(settingsProvider).crashOn) crash.start();
    _crashToggle ??= ref.listen<bool>(settingsProvider.select((s) => s.crashOn), (_, on) {
      if (!_running) return;
      on ? crash.start() : unawaited(crash.stop());
    });
  }

  /// Restart GPS (and crash detection) if it isn't running — e.g. the user
  /// granted permission in Settings or switched GPS on, then came back.
  Future<void> ensureLocation() async {
    if (!_running) return;
    if (ref.read(locationServiceProvider).running) return;
    await _startSensors();
  }

  Future<void> stop() async {
    _detach();
    try {
      await ref.read(crashServiceProvider).stop();
    } catch (_) {}
  }

  /// Teardown without touching other providers (safe inside onDispose).
  void _detach() {
    _running = false;
    _poll?.cancel();
    _crashToggle?.close();
    _crashToggle = null;
    for (final w in _feedWatch) {
      w.close();
    }
    _feedWatch.clear();
    try {
      _ch?.unsubscribe();
    } catch (_) {}
    _ch = null;
  }

  /// Re-pulls server truth (called on start, resume and periodically).
  Future<void> refreshAll() async {
    ref.read(locationServiceProvider).heartbeat();
    try {
      final n = await Backend.flushOfflineQueue(ref);
      if (n > 0) {
        final l = ref.read(l10nProvider);
        await loudPushRef(ref, l.t('sosSent'), l.t('sosSyncedOffline'));
      }
    } catch (_) {}
    unawaited(ref.read(sosFeedProvider.notifier).load());
    if (!hasSupabase || myUid == null) return;
    final me = ref.read(coarseLocationProvider);
    try {
      final s = await Repo.myOpenSos(me);
      ref.read(mySosProvider.notifier).state = s;
    } catch (_) {}
    try {
      final o = await Repo.myLiveOrder(me);
      ref.read(myOrderProvider.notifier).state = o;
    } catch (_) {}
    try {
      // Fresh row: the server may have taken me offline (expire_stale).
      final mp = await ref.refresh(myMechProvider.future);
      if (mp != null) {
        ref.read(mechOnlineProvider.notifier).state = mp.online && mp.approved;
        final job = await Repo.myActiveJob(mp.id, me);
        ref.read(activeJobProvider.notifier).state = job;
      }
    } catch (_) {}
  }

  void _subscribe() {
    if (!hasSupabase) return;
    try {
      _ch = sb.channel('ym-live')
        ..onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'sos_events',
            callback: (p) => _onSos(p.newRecord, inserted: true))
        ..onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'sos_events',
            callback: (p) => _onSos(p.newRecord, inserted: false))
        ..onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'sos_responders',
            callback: _onResponder)
        ..onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'mechanic_orders',
            callback: _onOrderInsert)
        ..onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'mechanic_orders',
            callback: _onOrderUpdate)
        // Someone took an order: other mechanics cannot see that update (RLS).
        ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'orders_taken',
            callback: _onOrderTaken)
        ..subscribe();
    } catch (_) {}
  }

  void _onSos(Map<String, dynamic> row, {required bool inserted}) {
    try {
      final LatLng me = ref.read(locationProvider) ?? ref.read(coarseLocationProvider);
      final ev = Repo.sosFromRow(row, me);
      final mine = ev.senderId != null && ev.senderId == myUid;
      if (mine) {
        final cur = ref.read(mySosProvider);
        if (cur != null && cur.id == ev.id) {
          ref.read(mySosProvider.notifier).state =
              ev.open ? ev.copyWith(responders: cur.responders) : null;
        }
        return;
      }
      final radius = ref.read(settingsProvider).sosRadiusKm;
      final within = (ev.distKm ?? 999) <= radius;
      final prev = ref.read(sosFeedProvider).where((e) => e.id == ev.id);
      // Far away: only keep an SOS already in my feed up to date.
      if (!within && prev.isEmpty) return;
      ref.read(sosFeedProvider.notifier).upsert(prev.isEmpty
          ? ev
          : ev.copyWith(responders: prev.first.responders));
      if (inserted && ev.open) {
        final l = ref.read(l10nProvider);
        unawaited(loudPushRef(
          ref,
          l.t('sosNearby'),
          '${ev.allProblems.map(l.problemName).join(', ')} · ${fmtKm(ev.distKm ?? 0)}',
          route: '/sos/view/${ev.id}',
        ));
      }
      // Responders get told when the sender closes the SOS.
      if (!inserted &&
          !ev.open &&
          ref.read(respondedSosProvider).contains(ev.id)) {
        final l = ref.read(l10nProvider);
        unawaited(loudPushRef(ref, 'SOS',
            ev.status == SosStatus.resolved ? l.t('sosClosedSolved') : l.t('sosClosedFalse')));
      }
    } catch (_) {}
  }

  void _onResponder(PostgresChangePayload p) {
    try {
      final sosId = p.newRecord['sos'] as String?;
      final rider = p.newRecord['rider'] as String?;
      if (sosId == null || rider == myUid) return;
      ref.read(sosFeedProvider.notifier).bumpResponders(sosId);
      final my = ref.read(mySosProvider);
      if (my != null && my.id == sosId) {
        ref.read(mySosProvider.notifier).state = my.copyWith(
            responders: my.responders + 1, status: SosStatus.responded);
        final l = ref.read(l10nProvider);
        unawaited(loudPushRef(ref, l.t('helpComing'), l.t('helpComingBody'),
            route: '/sos/track'));
      }
    } catch (_) {}
  }

  void _onOrderTaken(PostgresChangePayload p) {
    try {
      final id = p.newRecord['id'] as String?;
      if (id == null || ref.read(activeJobProvider)?.id == id) return;
      final open = ref.read(openOrdersProvider).valueOrNull ?? const <MechOrder>[];
      if (open.any((o) => o.id == id)) ref.invalidate(openOrdersProvider);
    } catch (_) {}
  }

  void _onOrderInsert(PostgresChangePayload p) {
    try {
      _offerOrder(Repo.orderFromRow(p.newRecord));
    } catch (_) {}
  }

  /// A searching order (new, searched again, released, wider radius): into
  /// my inbox with a loud alert, if I'm online and it is within my radius.
  void _offerOrder(MechOrder o) {
    try {
      if (!ref.read(mechOnlineProvider)) return;
      if (o.riderId == myUid || o.status != OrderStatus.searching || o.mechanicId != null) return;
      if (_dropped.contains(o.id)) return;
      final LatLng me = ref.read(locationProvider) ?? ref.read(coarseLocationProvider);
      final mp = ref.read(myMechProvider).valueOrNull;
      final d = o.point == null ? 0 : kmBetween(me, o.point!);
      if (mp != null && d > mp.radiusKm) return;
      // Calls go to mechanics on call who serve that engine (server: same rule).
      if (mp != null && (mp.kind == 'garage' || !servesEngine(mp.services, engineOf(o.allProblems)))) return;
      ref.invalidate(openOrdersProvider);
      final l = ref.read(l10nProvider);
      unawaited(loudPushRef(
        ref,
        l.t('newOrder'),
        '${o.allProblems.map(l.problemName).join(', ')} · ${fmtKm(d.toDouble())}',
        route: '/work',
      ));
    } catch (_) {}
  }

  Future<void> _onOrderUpdate(PostgresChangePayload p) async {
    try {
      final row = p.newRecord;
      final upd = Repo.orderFromRow(row);
      final l = ref.read(l10nProvider);

      // Rider side.
      final cur = ref.read(myOrderProvider);
      if (cur != null && cur.id == upd.id) {
        var next = upd.copyWith(mechanic: cur.mechanic);
        if (upd.mechanicId != null &&
            (cur.mechanic == null || cur.mechanic!.id != upd.mechanicId)) {
          final m = await Repo.mechanicById(
              upd.mechanicId!, ref.read(coarseLocationProvider));
          if (m != null) next = next.copyWith(mechanic: m);
        }
        ref.read(myOrderProvider.notifier).state = next;
        if (upd.status != cur.status) {
          unawaited(loudPushRef(ref, l.t('callMechanic'),
              l.t('st_${upd.status.name}'),
              route: '/call/track'));
        }
      }

      // Mechanic side.
      final job = ref.read(activeJobProvider);
      if (job != null && job.id == upd.id) {
        ref.read(activeJobProvider.notifier).state =
            upd.status.isLive ? upd : null;
        if (upd.status == OrderStatus.cancelled) {
          unawaited(loudPushRef(ref, l.t('orderCancelled'),
              upd.cancelReason ?? l.t('st_cancelled'), route: '/work'));
        } else if (upd.status == OrderStatus.closed) {
          unawaited(loudPushRef(ref, l.t('orderClosed'), l.t('thanksWork'),
              route: '/work'));
        }
      }

      if (ref.read(mechOnlineProvider)) {
        final known = ref.read(openOrdersProvider).valueOrNull?.any((e) => e.id == upd.id) ?? false;
        if (upd.status == OrderStatus.searching && !known) {
          _offerOrder(upd); // searched again / released / radius widened
        } else {
          ref.invalidate(openOrdersProvider); // e.g. someone else took it
        }
      }
    } catch (_) {}
  }
}

final liveSyncProvider = Provider<LiveSync>((ref) {
  final s = LiveSync(ref);
  ref.onDispose(s._detach);
  return s;
});
