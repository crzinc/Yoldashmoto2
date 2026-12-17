import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:vibration/vibration.dart';
import '../core/backend.dart';
import '../core/engine.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import '../core/map_view.dart';
import '../core/models.dart';
import '../core/notify.dart';
import '../core/prefs.dart';
import '../core/realtime.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/telemetry.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show openChat;
import 'directory_tow.dart' show servicesFilterProvider, showTowListSheet;

// ═════════════════════════ Entry points ═════════════════════════

/// iOS: a page, not a sheet. Over the home map a sheet would add a second
/// native map view, and UIKit then draws the sheet's Flutter content under
/// the big map: only the small map stays visible.
Future<void> showSosForm(BuildContext context) => defaultTargetPlatform == TargetPlatform.iOS
    ? context.push<void>('/sos/new')
    : showYmSheet(context, const SosFormSheet());
Future<void> showMySos(BuildContext context) => showYmSheet(context, const MySosSheet());
Future<void> showOtherSos(BuildContext context, String id) => showYmSheet(context, OtherSosSheet(id: id));

class SosFormScreen extends StatelessWidget {
  const SosFormScreen({super.key});
  @override
  Widget build(BuildContext context) => const YmSheetPage(child: SosFormSheet(asPage: true));
}

class SosTrackScreen extends StatelessWidget {
  const SosTrackScreen({super.key});
  @override
  Widget build(BuildContext context) => const YmSheetPage(child: MySosSheet(asPage: true));
}

class SosViewScreen extends StatelessWidget {
  final String id;
  const SosViewScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context) => YmSheetPage(child: OtherSosSheet(id: id, asPage: true));
}

void _closeSheet(BuildContext context, bool asPage) {
  if (asPage) {
    context.canPop() ? context.pop() : context.go('/map');
  } else {
    Navigator.of(context).pop();
  }
}

// ═════════════════════════ Pin picker ═════════════════════════

/// Mini map with a pin over the GPS fix and the address under it. Pan or
/// tap the map to correct an inaccurate fix; "My location" puts it back.
/// [initial] null = no fix yet (the map waits for one, we never guess).
class PinPicker extends ConsumerStatefulWidget {
  final LatLng? initial;
  final ValueChanged<LatLng> onChanged;
  final ValueChanged<String?>? onAddress;
  final double height;
  const PinPicker({super.key, required this.initial, required this.onChanged, this.onAddress, this.height = 190});
  @override
  ConsumerState<PinPicker> createState() => _PinPickerState();
}

class _PinPickerState extends ConsumerState<PinPicker> {
  final ctl = YmMapController();
  bool moved = false, dragging = false, looking = false;
  LatLng? at;
  String? address;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    at = widget.initial;
    if (at != null) _lookup(at!);
  }

  @override
  void didUpdateWidget(PinPicker old) {
    super.didUpdateWidget(old);
    // GPS fix arrived (or got better) after opening: follow it until the
    // rider moves the pin.
    final next = widget.initial;
    if (!moved && next != null && old.initial != next) {
      final first = at == null;
      at = next;
      ctl.move(next, first ? 17 : ctl.zoom);
      if (first || kmBetween(old.initial ?? next, next) > .03) _lookup(next);
    }
  }

  void _set(LatLng p) {
    moved = true;
    at = p;
    widget.onChanged(p);
    _lookup(p);
  }

  Future<void> _lookup(LatLng p) async {
    final seq = ++_seq;
    setState(() => looking = true);
    final a = await addressOf(p, ref.read(l10nProvider).lang);
    if (!mounted || seq != _seq) return;
    setState(() {
      looking = false;
      address = a;
    });
    widget.onAddress?.call(a);
  }

  Future<void> _myLocation() async {
    final l = ref.read(l10nProvider);
    final pos = await currentPos();
    final here = pos != null ? LatLng(pos.latitude, pos.longitude) : ref.read(locationProvider);
    if (!mounted) return;
    if (here == null) {
      ymToast(context, l.t('locationOff'));
      unawaited(openLocationFix());
      return;
    }
    HapticFeedback.selectionClick();
    await ctl.move(here, 17);
    if (!mounted) return;
    setState(() {
      at = here;
      moved = false;
    });
    widget.onChanged(here);
    _lookup(here);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final waiting = at == null && !moved;
    final coords = at == null ? null : '${at!.latitude.toStringAsFixed(5)}, ${at!.longitude.toStringAsFixed(5)}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: widget.height,
          child: Stack(alignment: Alignment.center, children: [
            Listener(
              onPointerDown: (_) => setState(() => dragging = true),
              onPointerUp: (_) => setState(() => dragging = false),
              onPointerCancel: (_) => setState(() => dragging = false),
              child: YmMap(
                controller: ctl,
                center: at ?? bakuCenter,
                zoom: at != null ? 17 : 12,
                onCameraMoveStarted: () {
                  if (dragging) moved = true;
                },
                onCameraIdle: (c) {
                  if (moved && c != at) _set(c);
                },
                onTap: (c) {
                  ctl.move(c);
                  _set(c);
                },
              ),
            ),
            // Pin tip on the map center; lifts while the map is dragged.
            IgnorePointer(
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 120),
                padding: EdgeInsets.only(bottom: dragging ? 52 : 36),
                child: const DestPin(),
              ),
            ),
            if (waiting)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: p.surface.withValues(alpha: .72),
                    child: Center(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const YmSpinner(size: 18),
                        const SizedBox(width: 10),
                        Flexible(child: Text(l.t('locating'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.place_outlined, size: 18, color: p.sos)),
        const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              waiting
                  ? l.t('locating')
                  : address ?? (looking ? l.t('addressLoading') : coords ?? ''),
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.3),
            ),
            if (address != null && coords != null)
              Text(coords, style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        const SizedBox(width: 8),
        YmBtn(l.t('myPlaceBtn'), kind: YmBtnKind.ghost, small: true, onTap: _myLocation),
      ]),
      const SizedBox(height: 4),
      Text(l.t('pinHint'), style: TextStyle(fontSize: 12, color: p.muted)),
    ]);
  }
}

// ═════════════════════════ SOS form ═════════════════════════

/// Quick tags of the SOS form, in display order (labels: `sosTag_<id>`).
const sosTags = ['flat', 'fuel', 'battery', 'chain', 'start', 'crash', 'other'];

IconData _sosTagIcon(String t) => switch (t) {
      'flat' => Icons.trip_origin_rounded,
      'fuel' => Icons.local_gas_station_rounded,
      'battery' => Icons.battery_alert_rounded,
      'chain' => Icons.link_off_rounded,
      'start' => Icons.key_rounded,
      'crash' => Icons.car_crash_rounded,
      _ => Icons.build_rounded,
    };

/// The SOS note helpers read: picked tags (in [sosTags] order), then the
/// rider's own text, e.g. "🛞 Flat tire, ⛽ Out of fuel · Khirdalan turn".
String composeSosNote(Set<String> picked, String note, String Function(String) label) => [
      if (picked.isNotEmpty) [for (final t in sosTags) if (picked.contains(t)) label(t)].join(', '),
      if (note.trim().isNotEmpty) note.trim(),
    ].join(' · ');

/// Demo `sosForm()`: type grid, note, phone, red "send" + ghost cancel.
class SosFormSheet extends ConsumerStatefulWidget {
  final bool asPage;
  const SosFormSheet({super.key, this.asPage = false});
  @override
  ConsumerState<SosFormSheet> createState() => _SosFormState();
}

class _SosFormState extends ConsumerState<SosFormSheet> {
  /// petrol | electric — the only thing asked about the bike.
  String? engine;

  /// Quick "what happened" tags. Matching stays by engine only; the tags
  /// go into the note so helpers know what to bring.
  final tags = <String>{};
  bool canMove = true;
  LatLng? pin;
  String? address;
  final note = TextEditingController();
  late final phone = TextEditingController(text: localPhone(ref.read(profilePhoneProvider)));
  bool sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepareLocation());
  }

  /// Right as SOS opens: ask for the permission / offer to turn GPS on, so
  /// the mini map gets a fix while the rider picks the problem type.
  Future<void> _prepareLocation() async {
    final issue = await checkLocation();
    if (!mounted) return;
    final l = ref.read(l10nProvider);
    switch (issue) {
      case LocationIssue.none:
        await ref.read(liveSyncProvider).ensureLocation();
        if (ref.read(locationProvider) == null) {
          final pos = await currentPos();
          if (pos != null && mounted && ref.read(locationProvider) == null) {
            ref.read(locationProvider.notifier).state = LatLng(pos.latitude, pos.longitude);
          }
        }
      case LocationIssue.serviceOff:
        final ok = await ymConfirm(context,
            title: l.t('gpsOffTitle'), body: l.t('gpsOffBody'), confirm: l.t('turnOn'), cancel: l.t('notNow'));
        // Back from settings, the app resume handler restarts the GPS stream.
        if (ok) await Geolocator.openLocationSettings();
      case LocationIssue.deniedForever:
        final ok = await ymConfirm(context,
            title: l.t('locPermTitle'), body: l.t('locPermBody'), confirm: l.t('openSettings'), cancel: l.t('notNow'));
        if (ok) await Geolocator.openAppSettings();
      case LocationIssue.denied:
        break; // declined the system dialog just now: the rider places the pin
    }
  }

  @override
  void dispose() {
    note.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = ref.read(l10nProvider);
    if (engine == null) {
      ymToast(context, l.t('pickEngine'));
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => sending = true);
    // Never guess where an emergency is: a GPS fix or a pin the rider set.
    var point = pin ?? ref.read(locationProvider);
    if (point == null) {
      final pos = await currentPos();
      if (pos != null) point = LatLng(pos.latitude, pos.longitude);
    }
    if (!mounted) return;
    if (point == null) {
      setState(() => sending = false);
      ymToast(context, l.t('sosNeedPlace'));
      return;
    }
    // A phone typed here is saved to the profile so helpers can call.
    if (phone.text.trim().isNotEmpty) {
      if (!isValidPhone(phone.text)) {
        setState(() => sending = false);
        ymToast(context, l.t('errPhone'));
        return;
      }
      final p = normalizePhone(phone.text);
      if (p != ref.read(profilePhoneProvider)) {
        ref.read(profilePhoneProvider.notifier).state = p;
        unawaited(Prefs.setStr(Prefs.phone, p));
        unawaited(Backend.updateProfile({'phone': p}));
      }
    }
    final ids = [engine!];
    final text = composeSosNote(tags, note.text, (t) => l.t('sosTag_$t'));
    final moves = canMove;
    final id = nid();
    var queued = false;
    if (hasSupabase) {
      try {
        await Backend.insertSos(
            id: id, problemIds: ids, point: point, comment: text, landmark: address, canMove: moves);
      } on PostgrestException catch (e) {
        // Rejected by the server (e.g. rate limit): queueing would not help.
        if (mounted) {
          setState(() => sending = false);
          ymToast(context, l.t(errorCode(e)));
        }
        return;
      } catch (_) {
        queued = true;
        ref.read(offlineQueueProvider.notifier).enqueue(
            Backend.encodeSosOp(id: id, problemIds: ids, point: point, comment: text, landmark: address, canMove: moves));
      }
    }
    if (!mounted) return;
    ref.read(mySosProvider.notifier).state = SosEvent(
      id: id,
      senderId: myUid,
      problemId: ids.first,
      problemIds: ids,
      point: point,
      createdAt: DateTime.now(),
      comment: text,
      landmark: address,
      canMove: moves,
    );
    await loudPush(ref, l.t('sosSent'), queued ? l.t('sosQueued') : ids.map(l.sosType).join(', '), route: '/sos/track');
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    _closeSheet(context, widget.asPage);
    messenger.showSnackBar(SnackBar(content: Text(queued ? l.t('sosQueued') : l.t('signalSent'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final radius = ref.watch(settingsProvider.select((s) => s.sosRadiusKm));
    final here = ref.watch(locationProvider);
    return YmSheetBody(children: [
      Text(l.t('callHelp'), style: context.text.headlineSmall),
      PinPicker(
        initial: here,
        onChanged: (v) => pin = v,
        onAddress: (a) => address = a,
      ),
      Text(l.f('radiusNotice', {'km': radius.toStringAsFixed(0)}), style: TextStyle(fontSize: 13, color: p.muted)),
      YmLbl(l.t('whichBike')),
      EnginePicker(
        selected: {?engine},
        tone: p.sos,
        title: (e) => l.t('engT_$e'),
        subtitle: (e) => l.t('engSub_$e'),
        onTap: (e) => setState(() => engine = e),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('whatHappenedQ')),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            for (final t in sosTags)
              YmBigTile(
                square: true,
                icon: _sosTagIcon(t),
                label: l.t('sosTag_$t').replaceFirst(RegExp(r'^\S+\s+'), ''),
                selected: tags.contains(t),
                onTap: () => setState(() => tags.contains(t) ? tags.remove(t) : tags.add(t)),
              ),
          ],
        ),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('bikeMovesQ')),
        const SizedBox(height: 6),
        YmSegmented<bool>(
          value: canMove,
          onChanged: (v) => setState(() => canMove = v),
          options: [(true, l.t('yes')), (false, l.t('noTow'))],
        ),
      ]),
      Row(children: [
        Icon(Icons.local_hospital_outlined, size: 18, color: p.sos),
        const SizedBox(width: 8),
        Expanded(child: Text(l.t('injuredQ'), style: TextStyle(fontSize: 13, color: p.muted))),
        YmBtn(l.t('callAmbulance'), small: true, kind: YmBtnKind.ghost, onTap: () => callPhone('103')),
      ]),
      YmField(label: l.t('sosNoteLbl'), hint: l.t('sosNoteHint'), ctrl: note, maxLines: 3, minLines: 2, maxLength: 200),
      YmPhoneField(label: l.t('phone'), ctrl: phone),
      if (ref.watch(profilePhoneProvider).isEmpty) Text(l.t('addPhoneHint'), style: TextStyle(fontSize: 12.5, color: p.muted)),
      YmBtn(l.t('sendSignal'), kind: YmBtnKind.sos, block: true, busy: sending, onTap: sending ? null : _send),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: () => _closeSheet(context, widget.asPage)),
    ]);
  }
}

// ═════════════════════════ My SOS ═════════════════════════

/// Demo `mySosSheet()`: details, responders, tow/masters, close signal.
class MySosSheet extends ConsumerStatefulWidget {
  final bool asPage;
  const MySosSheet({super.key, this.asPage = false});
  @override
  ConsumerState<MySosSheet> createState() => _MySosState();
}

class _MySosState extends ConsumerState<MySosSheet> {
  List<Contact> responders = const [];
  Timer? _poll;
  bool closing = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final s = ref.read(mySosProvider);
    if (s == null) return;
    final r = await Repo.sosResponders(s.id);
    if (mounted) setState(() => responders = r);
  }

  Future<void> _close(SosEvent s, {required bool resolved}) async {
    final l = ref.read(l10nProvider);
    setState(() => closing = true);
    // Not sent yet (offline): dropping it from the outbox is enough.
    final wasQueued = Backend.dropQueuedSos(ref.read(offlineQueueProvider.notifier), s.id);
    final ok = await Backend.closeSos(s.id, resolved: resolved) || wasQueued;
    if (!mounted) return;
    if (!ok) {
      setState(() => closing = false);
      ymToast(context, l.t('errNetwork'));
      return;
    }
    ref.read(mySosProvider.notifier).state = null;
    ref.read(sosFeedProvider.notifier).remove(s.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    _closeSheet(context, widget.asPage);
    messenger.showSnackBar(SnackBar(content: Text(l.t('signalClosed'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final s = ref.watch(mySosProvider);
    ref.listen(mySosProvider.select((e) => e?.responders), (_, __) => _load());
    if (s == null) {
      return YmSheetBody(children: [
        Text(l.t('noActiveSos'), style: context.text.headlineSmall),
        YmBtn(l.t('close'), kind: YmBtnKind.ghost, block: true, onTap: () => _closeSheet(context, widget.asPage)),
      ]);
    }
    final contacts = ref.watch(emergencyContactsProvider);
    final svc = engineOf(s.allProblems);
    final names = responders.map((e) => e.name).join(', ');
    return YmSheetBody(children: [
      Text('${L10n.sosEmoji(s.problemId)} ${s.allProblems.map(l.sosType).join(', ')}',
          style: context.text.headlineSmall?.copyWith(color: p.sos)),
      YmKv([
        (
          l.t('place'),
          s.landmark?.isNotEmpty == true
              ? s.landmark
              : '${s.point.latitude.toStringAsFixed(4)}, ${s.point.longitude.toStringAsFixed(4)}'
        ),
        (l.t('note'), s.comment),
        (l.t('time'), l.ago(s.createdAt)),
        (
          l.t('comingList'),
          names.isNotEmpty ? names : (s.responders > 0 ? l.n('respondersComing', s.responders) : l.t('awaiting'))
        ),
      ]),
      for (final r in responders)
        YmCard(padding: const EdgeInsets.fromLTRB(14, 8, 8, 8), children: [
          Row(children: [
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (r.kind == 'mechanic' || r.kind == 'tow')
                  TextSpan(text: '  · ${l.t('helper_${r.kind}')}', style: TextStyle(color: p.muted, fontSize: 13)),
              ])),
            ),
            if (r.id != null)
              YmBtn(l.t('chat'), small: true, kind: YmBtnKind.ghost,
                  onTap: () => openChat(context, ref, 'sos', refId: s.id, other: r.id, title: r.name)),
            if (r.phone != null) ...[
              const SizedBox(width: 6),
              YmBtn(l.t('call'), small: true, onTap: () => callPhone(r.phone)),
            ],
          ]),
        ]),
      YmBtn(l.t('nearTows'), kind: YmBtnKind.blue, block: true, onTap: () {
        _closeSheet(context, widget.asPage);
        showTowListSheet(context);
      }),
      YmBtn(l.t('nearMasters') + (svc != null ? ' · ${l.t('eng_$svc')}' : ''), kind: YmBtnKind.ghost, block: true,
          onTap: () {
        ref.read(servicesFilterProvider.notifier).state = svc;
        _closeSheet(context, widget.asPage);
        context.go('/masters');
      }),
      if (ref.watch(sessionProvider).role == UserRole.rider && ref.watch(myOrderProvider) == null)
        YmBtn(l.t('callMasterNow'), kind: YmBtnKind.ghost, block: true, onTap: () {
          _closeSheet(context, widget.asPage);
          context.push('/call/new');
        }),
      YmBtn(l.t('shareLoc'), kind: YmBtnKind.ghost, block: true, onTap: () {
        final msg = '${l.t('shareSosText')} ${shareLocationUrl(s.point)}';
        contacts.isNotEmpty ? smsMany(contacts, msg) : Share.share(msg);
      }),
      YmBtn(l.t('closeSignal'),
          kind: YmBtnKind.sos, block: true, busy: closing, onTap: closing ? null : () => _close(s, resolved: true)),
      Center(
        child: TextButton(
          onPressed: closing ? null : () => _close(s, resolved: false),
          child: Text(l.t('falseAlarm'), style: TextStyle(color: p.muted, fontSize: 14)),
        ),
      ),
    ]);
  }
}

// ═════════════════════════ Someone else's SOS ═════════════════════════

/// Demo `sosSheet()`: who, where, I'm coming / can't come, navigate, call.
class OtherSosSheet extends ConsumerStatefulWidget {
  final String id;
  final bool asPage;
  const OtherSosSheet({super.key, required this.id, this.asPage = false});
  @override
  ConsumerState<OtherSosSheet> createState() => _OtherSosState();
}

class _OtherSosState extends ConsumerState<OtherSosSheet> {
  Contact? sender;
  bool busy = false;

  /// Opened from a push: the feed may not have this SOS yet (no GPS fix,
  /// first load still running), so it is fetched by id.
  bool fetching = false;

  /// Another mechanic / tow is already on the way (not for me any more).
  bool taken = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(respondedSosProvider).contains(widget.id)) _loadSender();
    if (!ref.read(sosFeedProvider).any((e) => e.id == widget.id)) _fetch();
  }

  Future<void> _fetch() async {
    setState(() => fetching = true);
    try {
      final s = await Repo.sosById(widget.id, hereOf(ref));
      if (!mounted) return;
      final kind = helperKindOf(ref.read(myMechProvider).valueOrNull, ref.read(myTowProvider).valueOrNull);
      taken = s != null && s.open && s.takenFor(kind, myUid);
      // Into the feed: realtime keeps it up to date from now on.
      if (s != null && s.open && !taken) ref.read(sosFeedProvider.notifier).upsert(s);
    } catch (_) {}
    if (mounted) setState(() => fetching = false);
  }

  Future<void> _loadSender() async {
    final c = await Repo.sosSender(widget.id);
    if (mounted) setState(() => sender = c);
  }

  Future<void> _go(SosEvent s) async {
    final l = ref.read(l10nProvider);
    setState(() => busy = true);
    final r = await Backend.respondToSos(s.id);
    if (!mounted) return;
    setState(() => busy = false);
    if (r != 'ok') {
      if (r != null) ref.read(sosFeedProvider.notifier).remove(s.id);
      ymToast(context, l.t(switch (r) { 'taken' => 'sosTakenBody', 'closed' => 'sosClosedBody', _ => 'errNetwork' }));
      return;
    }
    HapticFeedback.mediumImpact();
    _setResponded({...ref.read(respondedSosProvider), s.id});
    ref.read(sosFeedProvider.notifier).bumpResponders(s.id);
    await _loadSender();
    if (mounted) ymToast(context, l.t('youAreComingToast'));
  }

  /// Persisted so "I'm coming" survives an app restart.
  void _setResponded(Set<String> ids) {
    final keep = ids.length > 50 ? ids.skip(ids.length - 50).toSet() : ids;
    ref.read(respondedSosProvider.notifier).state = keep;
    Prefs.setList(Prefs.responded, keep.toList());
  }

  Future<void> _cancel(SosEvent s) async {
    setState(() => busy = true);
    await Backend.unrespondSos(s.id);
    if (!mounted) return;
    _setResponded({...ref.read(respondedSosProvider)}..remove(s.id));
    ref.read(sosFeedProvider.notifier).upsert(s.copyWith(responders: (s.responders - 1).clamp(0, 999)));
    setState(() {
      busy = false;
      sender = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    // Gone from the feed: closed, or only out of my radius after a reload?
    ref.listen<List<SosEvent>>(sosFeedProvider, (prev, next) {
      bool has(List<SosEvent>? l) => l?.any((e) => e.id == widget.id) ?? false;
      if (has(prev) && !has(next) && !fetching) _fetch();
    });
    final s = ref.watch(sosFeedProvider).where((e) => e.id == widget.id).firstOrNull;
    if (s == null && fetching) {
      return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    }
    if (s == null) {
      return YmSheetBody(children: [
        Text(l.t(taken ? 'sosTaken' : 'sosClosed'), style: context.text.headlineSmall),
        Text(l.t(taken ? 'sosTakenBody' : 'sosClosedBody'), style: TextStyle(color: p.muted)),
        YmBtn(l.t('close'), kind: YmBtnKind.ghost, block: true, onTap: () => _closeSheet(context, widget.asPage)),
      ]);
    }
    final iGo = ref.watch(respondedSosProvider).contains(s.id);
    final svc = engineOf(s.allProblems);
    return YmSheetBody(children: [
      Text('${L10n.sosEmoji(s.problemId)} ${s.allProblems.map(l.sosType).join(', ')}',
          style: context.text.headlineSmall?.copyWith(color: p.sos)),
      YmKv([
        (l.t('riderLbl'), sender?.name),
        (l.t('distance'), fmtKm(s.distKm ?? 0)),
        (l.t('time'), l.ago(s.createdAt)),
        (l.t('phone'), iGo ? fmtPhone(sender?.phone) : null),
        (l.t('note'), [s.landmark, s.comment].whereType<String>().where((e) => e.isNotEmpty).join(' · ')),
        (l.t('bikeLbl'), s.canMove ? l.t('bikeMoves') : l.t('bikeNoMove')),
        (l.t('comingList'), s.responders > 0 ? l.f('nComing', {'n': '${s.responders}'}) : l.t('nobodyYet')),
      ]),
      if (s.photos.isNotEmpty)
        SizedBox(
          height: 90,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final u in s.photos)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(u, width: 90, height: 90, fit: BoxFit.cover)),
              ),
          ]),
        ),
      iGo
          ? YmBtn(l.t('cantCome'), kind: YmBtnKind.ghost, block: true, busy: busy, onTap: busy ? null : () => _cancel(s))
          : YmBtn(l.t('canHelp'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: busy ? null : () => _go(s)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        YmBtn(l.t('wazeGo'), kind: YmBtnKind.ghost, small: true, onTap: () => openNav(s.point, waze: true)),
        YmBtn('Google Maps', kind: YmBtnKind.ghost, small: true, onTap: () => openNav(s.point)),
        if (iGo && sender?.phone != null) YmBtn(l.t('call'), small: true, onTap: () => callPhone(sender!.phone)),
        if (iGo)
          YmBtn(l.t('chat'), small: true,
              onTap: () => openChat(context, ref, 'sos', refId: s.id, title: sender?.name ?? l.t('riderLbl'))),
      ]),
      YmBtn(l.t('nearMasters') + (svc != null ? ' · ${l.t('eng_$svc')}' : ''), kind: YmBtnKind.ghost, block: true,
          onTap: () {
        ref.read(servicesFilterProvider.notifier).state = svc;
        _closeSheet(context, widget.asPage);
        context.go('/masters');
      }),
      Center(
        child: TextButton(
          onPressed: () async {
            final r = await ymPrompt(context,
                title: l.t('reportSos'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
            if (r != null) {
              await Backend.report('sos', s.id, r);
              if (context.mounted) ymToast(context, l.t('reportSent'));
            }
          },
          child: Text(l.t('report'), style: TextStyle(color: p.muted, fontSize: 13)),
        ),
      ),
    ]);
  }
}

// ═════════════════════════ Crash countdown ═════════════════════════

/// Demo `.crash`: full red screen, huge countdown, white "I'M OK".
/// [test] = triggered manually; never sends a real SOS.
class CrashScreen extends ConsumerStatefulWidget {
  final bool test;
  const CrashScreen({super.key, this.test = false});
  @override
  ConsumerState<CrashScreen> createState() => _CrashState();
}

class _CrashState extends ConsumerState<CrashScreen> {
  late int sec = ref.read(crashServiceProvider).countdownSec;
  Timer? t;
  bool sent = false;

  /// The SOS could not be sent (server refused / no location): the screen
  /// stays with a 112 button instead of pretending help is on the way.
  bool failed = false;

  @override
  void initState() {
    super.initState();
    if (!widget.test) {
      final l = ref.read(l10nProvider);
      unawaited(showCrashAlert(l.t('crashQ'), l.t('crashAlertBody')));
    }
    _buzz();
    t = Timer.periodic(Duration(milliseconds: widget.test ? 400 : 1000), (x) {
      if (sec <= 1) {
        x.cancel();
        _fire();
      } else {
        setState(() => sec--);
        _buzz();
      }
    });
  }

  Future<void> _buzz() async {
    HapticFeedback.heavyImpact();
    if (widget.test) return;
    try {
      if (await Vibration.hasVibrator()) Vibration.vibrate(duration: 400);
    } catch (_) {}
  }

  void _leave(String msg) {
    final messenger = ScaffoldMessenger.of(context);
    context.canPop() ? context.pop() : context.go('/map');
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _fire() async {
    if (sent) return;
    final l = ref.read(l10nProvider);
    if (widget.test) {
      _leave(l.t('testOk'));
      return;
    }
    setState(() => sent = true);
    unawaited(cancelCrashAlert());
    final pos = await currentPos();
    final LatLng? point = pos != null ? LatLng(pos.latitude, pos.longitude) : ref.read(locationProvider);
    // true = stored on the server, false = queued (offline), null = not sent.
    bool? delivered;
    if (point != null) {
      // auto=true: the server also SMSes the emergency contacts.
      final id = nid();
      try {
        await Backend.insertSos(
            id: id,
            problemIds: const ['accident'],
            point: point,
            comment: l.t('crashAutoComment'),
            canMove: false,
            auto: true);
        delivered = true;
      } on PostgrestException catch (e, st) {
        reportError(e, st, 'crash.insertSos');
      } catch (_) {
        if (hasSupabase) {
          ref.read(offlineQueueProvider.notifier).enqueue(Backend.encodeSosOp(
              id: id,
              problemIds: const ['accident'],
              point: point,
              comment: l.t('crashAutoComment'),
              canMove: false,
              auto: true));
          delivered = false;
        }
      }
      if (delivered != null) {
        ref.read(mySosProvider.notifier).state = SosEvent(
            id: id,
            senderId: myUid,
            problemId: 'accident',
            problemIds: const ['accident'],
            point: point,
            canMove: false,
            createdAt: DateTime.now());
      }
    }
    if (delivered == null) {
      await loudPush(ref, l.t('crashNotSent'), l.t('crashNotSentBody'));
    } else {
      await loudPush(ref, l.t('crashSent'), l.t(delivered ? 'crashSentBody' : 'sosQueued'), route: '/sos/track');
    }
    // Fallback if server SMS is not configured / the rider is conscious.
    final contacts = ref.read(emergencyContactsProvider);
    if (contacts.isNotEmpty) {
      try {
        await smsMany(contacts, point != null ? '${l.t('crashSms')} ${shareLocationUrl(point)}' : l.t('crashSms'));
      } catch (_) {}
    }
    if (!mounted) return;
    if (delivered == null) {
      setState(() => failed = true);
      return;
    }
    context.go('/sos/track');
  }

  @override
  void dispose() {
    t?.cancel();
    if (!widget.test) unawaited(cancelCrashAlert());
    try {
      Vibration.cancel();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    if (failed) {
      return Scaffold(
        backgroundColor: p.sos,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              YmH1(l.t('crashNotSent'), color: p.onSos),
              const SizedBox(height: 16),
              Text(l.t('crashNotSentBody'),
                  textAlign: TextAlign.center, style: TextStyle(color: p.onSos, fontSize: 15, height: 1.4)),
              const SizedBox(height: 24),
              Material(
                color: p.onSos,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => callPhone('112'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
                    child: Text(l.t('call112'), style: TextStyle(color: p.sos, fontSize: 22, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.canPop() ? context.pop() : context.go('/map'),
                child: Text(l.t('close'), style: TextStyle(color: p.onSos, fontSize: 15)),
              ),
            ]),
          ),
        ),
      );
    }
    return PopScope(
      canPop: widget.test,
      child: Scaffold(
        backgroundColor: p.sos,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              YmH1(l.t('crashQ'), color: p.onSos),
              const SizedBox(height: 16),
              sent
                  ? SizedBox(height: 128, child: Center(child: YmSpinner(color: p.onSos, size: 48)))
                  : Text('$sec', style: ymDisplay(context, 128, color: p.onSos)),
              const SizedBox(height: 16),
              Text(l.t('crashText'),
                  textAlign: TextAlign.center, style: TextStyle(color: p.onSos, fontSize: 15, height: 1.4)),
              const SizedBox(height: 24),
              Material(
                color: p.onSos,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: sent
                      ? null
                      : () {
                          t?.cancel();
                          _leave(l.t('notSent'));
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
                    child: Text(l.t('imOkCaps'),
                        style: TextStyle(color: p.sos, fontSize: 22, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
              if (widget.test) ...[
                const SizedBox(height: 16),
                Text(l.t('crashTestNote'), style: TextStyle(color: p.onSos.withValues(alpha: .85), fontSize: 13)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
