import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../core/backend.dart';
import '../core/demo.dart';
import '../core/engine.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import '../core/map_ex.dart';
import '../core/map_view.dart';
import '../core/models.dart';
import '../core/notify.dart';
import '../core/realtime.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show openChat;
import 'home_map.dart' show setMechOnline;
import 'directory_tow.dart' show MasterForm, mechanicsOnCall, showMasterSheet, workshopsNear;
import 'sos.dart' show PinPicker;

// ═════════════════════════ Rider: call a mechanic ═════════════════════════

/// "Don't want to ride to a workshop? Call a mechanic": the rider picks
/// petrol / electric and the place; the call goes to mobile mechanics
/// (on call, online) who serve that engine. Nearest workshops stay one tap
/// away as the alternative.
class CallMechanicScreen extends ConsumerStatefulWidget {
  const CallMechanicScreen({super.key});
  @override
  ConsumerState<CallMechanicScreen> createState() => _CallState();
}

class _CallState extends ConsumerState<CallMechanicScreen> {
  String? engine;
  String? bikeId;
  final comment = TextEditingController();
  final landmark = TextEditingController();
  LatLng? pin;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    bikeId = ref.read(selectedBikeProvider);
    // One live call at a time (the server refuses a second one).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(myOrderProvider) != null) context.pushReplacement('/call/track');
    });
  }

  @override
  void dispose() {
    comment.dispose();
    landmark.dispose();
    super.dispose();
  }

  Future<void> _submit(List<Bike> bikes) async {
    final l = ref.read(l10nProvider);
    final e = engine;
    if (e == null) {
      ymToast(context, l.t('pickEngine'));
      return;
    }
    // Never guess the place: a GPS fix or a pin the rider moved.
    final point = pin ?? ref.read(locationProvider);
    if (point == null) {
      ymToast(context, l.t('sosNeedPlace'));
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => sending = true);
    try {
      final bike = bikes.where((b) => b.id == bikeId).firstOrNull;
      final ids = [e];
      String? id;
      if (hasSupabase) {
        id = await Backend.createOrder(
          problemIds: ids,
          point: point,
          bikeId: bike?.id,
          bikeTitle: bike?.title,
          comment: comment.text.trim(),
          landmark: landmark.text.trim(),
          radiusKm: MatchingService.baseRadiusKm,
        );
        if (id == null) throw Exception('order');
      }
      ref.read(myOrderProvider.notifier).state = MechOrder(
        id: id ?? nid(),
        problemId: e,
        problemIds: ids,
        status: OrderStatus.searching,
        createdAt: DateTime.now(),
        point: point,
        bikeTitle: bike?.title,
        comment: comment.text.trim(),
        landmark: landmark.text.trim(),
      );
      if (mounted) context.pushReplacement('/call/track');
    } catch (e) {
      if (mounted) ymToast(context, l.t(errorCode(e)));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final here = ref.watch(locationProvider);
    final bikes = ref.watch(bikesProvider).valueOrNull ?? const <Bike>[];
    final mechs = ref.watch(mechanicsProvider).valueOrNull ?? const <MechanicInfo>[];
    if (bikeId == null && bikes.isNotEmpty) bikeId = bikes.first.id;
    final onCall = mechanicsOnCall(mechs, engine: engine, km: MatchingService.baseRadiusKm);
    final shop = workshopsNear(mechs, engine: engine).firstOrNull;
    return YmScaffold(
      title: l.t('callMechanic'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
        children: [
          YmAppear(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('callTitle'), style: context.text.headlineSmall),
              const SizedBox(height: 6),
              Text(l.t('callSub'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
            ]),
          ),
          const SizedBox(height: YmSpace.xl),
          YmAppear(
            index: 1,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              YmLbl(l.t('whichBike')),
              const SizedBox(height: 8),
              EnginePicker(
                selected: {?engine},
                title: (e) => l.t('engT_$e'),
                subtitle: (e) => l.t('engSub_$e'),
                onTap: (e) => setState(() => engine = e),
              ),
            ]),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: engine == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: YmSpace.md),
                    child: _Availability(onCall: onCall, shop: shop),
                  ),
          ),
          const SizedBox(height: YmSpace.xl),
          YmAppear(
            index: 2,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              YmLbl(l.t('whereAreYou')),
              const SizedBox(height: 8),
              PinPicker(initial: here, onChanged: (v) => pin = v),
              const SizedBox(height: YmSpace.md),
              YmField(hint: l.t('landmarkHint'), ctrl: landmark, maxLength: 150, prefix: const Icon(Icons.place_outlined, size: 20)),
            ]),
          ),
          const SizedBox(height: YmSpace.xl),
          YmAppear(
            index: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              YmLbl(l.t('bike')),
              const SizedBox(height: 8),
              if (bikes.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: YmBtn(l.t('addBike'), small: true, kind: YmBtnKind.ghost, icon: Icons.add_rounded, onTap: () => context.push('/garage')),
                )
              else
                Column(children: [
                  for (final (i, b) in bikes.indexed) ...[
                    if (i > 0) const SizedBox(height: 8),
                    YmBigTile(
                      icon: Icons.two_wheeler_rounded,
                      label: b.title,
                      height: 52,
                      selected: bikeId == b.id,
                      onTap: () => setState(() => bikeId = b.id),
                    ),
                  ],
                ]),
              const SizedBox(height: YmSpace.md),
              YmField(hint: l.t('callCommentHint'), ctrl: comment, maxLines: 3, minLines: 1, maxLength: 300),
            ]),
          ),
          const SizedBox(height: YmSpace.lg),
          YmSection(footer: l.t('docsPrivate'), children: [
            YmRow(icon: Icons.payments_outlined, title: l.t('priceFrom15'), subtitle: l.t('priceNote')),
          ]),
        ],
      ),
      bottomBar: YmBtn(
        engine == null ? l.t('pickEngine') : l.t('callNowBtn'),
        kind: YmBtnKind.accent,
        block: true,
        busy: sending,
        icon: Icons.bolt_rounded,
        onTap: sending || engine == null ? null : () => _submit(bikes),
      ),
    );
  }
}

/// Who can come right now, and the nearest workshop as the alternative.
class _Availability extends ConsumerWidget {
  final List<MechanicInfo> onCall;
  final MechanicInfo? shop;
  const _Availability({required this.onCall, required this.shop});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final any = onCall.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend((any ? p.ok : YmColors.warn).withValues(alpha: .10), p.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (any ? p.ok : YmColors.warn).withValues(alpha: .5)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          YmDot(any ? p.ok : YmColors.warn, size: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              any ? '${l.n('onCallNear', onCall.length)} · ${l.f('nearestKm', {'km': fmtKm(onCall.first.distKm)})}' : l.t('nobodyOnCall'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.3),
            ),
          ),
        ]),
        if (!any) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 20),
            child: Text(l.t('nobodyOnCallSub'), style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35)),
          ),
        ],
        if (shop != null) ...[
          const SizedBox(height: 10),
          Divider(color: p.line, height: 1),
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.store_mall_directory_outlined, size: 20, color: p.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(l.f('orRideTo', {'name': shop!.name, 'km': fmtKm(shop!.distKm)}),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
            ),
            const SizedBox(width: 8),
            YmBtn(l.t('routeBtn'), small: true, kind: YmBtnKind.ghost, onTap: () => openNav(shop!.point!)),
          ]),
        ],
      ]),
    );
  }
}

/// Rider's order lifecycle: searching → matched → live tracking → rate.
class OrderTrackScreen extends ConsumerStatefulWidget {
  const OrderTrackScreen({super.key});
  @override
  ConsumerState<OrderTrackScreen> createState() => _OrderTrackState();
}

class _OrderTrackState extends ConsumerState<OrderTrackScreen> {
  Timer? _tick;
  int _elapsed = 0;
  bool _widened = false;
  RouteInfo? _route;
  DateTime _lastRoute = DateTime.fromMillisecondsSinceEpoch(0);
  bool busy = false;
  bool _ticking = false; // a tick awaits the network; the next ones skip

  @override
  void initState() {
    super.initState();
    final o = ref.read(myOrderProvider);
    if (o != null) {
      _elapsed = DateTime.now().difference(o.createdAt).inSeconds.clamp(0, 600);
      _widened = o.radiusKm > MatchingService.baseRadiusKm;
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _onTick() async {
    if (_ticking) return;
    _ticking = true;
    try {
      await _tickOnce();
    } finally {
      _ticking = false;
    }
  }

  Future<void> _tickOnce() async {
    final o = ref.read(myOrderProvider);
    if (o == null || !mounted) return;
    if (o.status == OrderStatus.searching) {
      setState(() => _elapsed++);
      // Local preview: simulate the first accept.
      if (!hasSupabase && _elapsed == 5) {
        final m = Demo.mechanics.first;
        ref.read(myOrderProvider.notifier).state = o.copyWith(status: OrderStatus.accepted, mechanic: m, mechanicId: m.id);
        return;
      }
      const t = MatchingService.searchTimeoutSec;
      if (_elapsed == t && !_widened) {
        _widened = true;
        final r = MatchingService.baseRadiusKm + MatchingService.widenKm;
        await Backend.setOrderStatus(o.id, 'searching', radiusKm: r);
        ref.read(myOrderProvider.notifier).state = o.copyWith(radiusKm: r);
      } else if (_elapsed >= t * 2) {
        if (!await Backend.setOrderStatus(o.id, 'noMechanic')) return; // retried next tick
        ref.read(myOrderProvider.notifier).state = o.copyWith(status: OrderStatus.noMechanic);
        final l = ref.read(l10nProvider);
        await loudPush(ref, l.t('st_noMechanic'), l.t('noMechBody'));
      }
      return;
    }
    // Live: refresh mechanic position + ETA every 10 s.
    if (o.status.hasMechanic && _elapsed++ % 10 == 0 && o.mechanicId != null && hasSupabase) {
      final m = await Repo.mechanicById(o.mechanicId!, ref.read(coarseLocationProvider));
      final cur = ref.read(myOrderProvider);
      if (m != null && cur != null && cur.id == o.id) {
        ref.read(myOrderProvider.notifier).state = cur.copyWith(mechanic: m);
      }
    }
    final mp = o.mechanic?.point;
    if (mp != null && o.point != null && DateTime.now().difference(_lastRoute).inSeconds > 30 &&
        (o.status == OrderStatus.accepted || o.status == OrderStatus.onTheWay)) {
      _lastRoute = DateTime.now();
      final r = await fetchRoute(mp, o.point!);
      if (mounted) setState(() => _route = r);
    }
  }

  Future<void> _retry(MechOrder o) async {
    setState(() {
      busy = true;
      _elapsed = 0;
      _widened = false;
    });
    final ok = await Backend.setOrderStatus(o.id, 'searching', radiusKm: MatchingService.baseRadiusKm);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return ymToast(context, ref.read(l10nProvider).t('errNetwork'));
    // The server restarts the order clock too (guard_order).
    ref.read(myOrderProvider.notifier).state =
        o.copyWith(status: OrderStatus.searching, radiusKm: MatchingService.baseRadiusKm, createdAt: DateTime.now());
  }

  Future<void> _cancel(MechOrder o) async {
    final l = ref.read(l10nProvider);
    String? reason;
    if (o.status.hasMechanic) {
      reason = await ymPrompt(context, title: l.t('cancelReason'), hint: l.t('cancelReasonHint'), confirm: l.t('cancelOrder'), cancel: l.t('back'));
      if (reason == null) return;
    } else {
      final ok = await ymConfirm(context, title: l.t('cancelOrder'), body: l.t('cancelFreeBody'), confirm: l.t('cancelOrder'), cancel: l.t('back'), destructive: true);
      if (!ok) return;
    }
    final ok = await Backend.setOrderStatus(o.id, 'cancelled', reason: reason);
    if (!mounted) return;
    if (!ok) return ymToast(context, l.t('errNetwork'));
    ref.read(myOrderProvider.notifier).state = null;
    context.go('/map');
  }

  Future<void> _confirmAndRate(MechOrder o) async {
    final l = ref.read(l10nProvider);
    setState(() => busy = true);
    final ok = await Backend.setOrderStatus(o.id, 'closed');
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return ymToast(context, l.t('errNetwork'));
    final r = await showYmSheet<(int, String, List<String>)>(context, _RateSheet(name: o.mechanic?.name ?? ''));
    if (r != null) {
      await Backend.review(mechanicId: o.mechanicId, orderId: o.id, stars: r.$1, text: r.$2, tags: r.$3);
    }
    ref.read(myOrderProvider.notifier).state = null;
    if (mounted) {
      ymToast(context, l.t('thanksRating'));
      context.go('/map');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final o = ref.watch(myOrderProvider);
    if (o == null) {
      return YmScaffold(
        title: l.t('myOrder'),
        body: Center(child: YmEmpty(l.t('noActiveOrder'), icon: Icons.check_circle_outline_rounded, actionLabel: l.t('toMap'), onAction: () => context.go('/map'))),
      );
    }
    return switch (o.status) {
      OrderStatus.searching || OrderStatus.created => _searching(l, o),
      OrderStatus.noMechanic => _noMechanic(l, o),
      OrderStatus.cancelled || OrderStatus.closed => _ended(l, o),
      _ => _live(l, o),
    };
  }

  Widget _searching(L10n l, MechOrder o) => YmScaffold(
        title: l.t('myOrder'),
        body: Padding(
          padding: const EdgeInsets.all(YmSpace.page),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Center(child: _Radar(emoji: engineEmoji(engineOf(o.allProblems)))),
            const SizedBox(height: YmSpace.xxl),
            Text(l.t('searchingMech'), textAlign: TextAlign.center, style: context.text.headlineSmall),
            const SizedBox(height: 8),
            Text(
              _widened ? l.f('widenedTo', {'km': o.radiusKm.toStringAsFixed(0)}) : l.t('searchingBody'),
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(color: context.muted),
            ),
            const SizedBox(height: YmSpace.lg),
            Text(_mmss(_elapsed), textAlign: TextAlign.center, style: context.text.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            const Spacer(),
            YmMeta([o.allProblems.map(l.problemName).join(', '), o.bikeTitle], style: context.text.bodySmall),
            const SizedBox(height: YmSpace.md),
            Center(
              child: TextButton.icon(
                onPressed: () => context.go('/masters'),
                icon: Icon(Icons.store_mall_directory_outlined, size: 18, color: context.muted),
                label: Text(l.t('waitOrRide'), style: TextStyle(color: context.muted, fontSize: 13.5)),
              ),
            ),
          ]),
        ),
        bottomBar: OutlinedButton(onPressed: () => _cancel(o), child: Text(l.t('cancelOrder'))),
      );

  Widget _noMechanic(L10n l, MechOrder o) {
    final shops = workshopsNear(ref.watch(mechanicsProvider).valueOrNull ?? const [], engine: engineOf(o.allProblems)).take(3).toList();
    return YmScaffold(
        title: l.t('myOrder'),
        body: ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
          Text(l.t('st_noMechanic'), style: context.text.headlineSmall),
          const SizedBox(height: 8),
          Text(l.t('noMechBody'), style: context.text.bodyMedium?.copyWith(color: context.muted)),
          if (shops.isNotEmpty)
            YmSection(title: l.t('rideToWorkshop'), children: [
              for (final m in shops)
                YmRow(
                  icon: Icons.store_mall_directory_outlined,
                  title: m.name,
                  subtitle: [fmtKm(m.distKm), m.hours].whereType<String>().join(' · '),
                  trailing: YmBtn(l.t('routeBtn'), small: true, kind: YmBtnKind.ghost, onTap: () => openNav(m.point!)),
                  onTap: () => showMasterSheet(context, m),
                ),
            ]),
          YmSection(title: l.t('alternatives'), children: [
            YmRow(icon: Icons.build_outlined, title: l.t('garageMechanics'), subtitle: l.t('garageMechanicsSub'), onTap: () => context.go('/masters')),
            YmRow(icon: Icons.local_shipping_outlined, title: l.t('findTow'), onTap: () => context.push('/tow-list')),
            YmRow(icon: Icons.sos_outlined, title: l.t('askRiders'), subtitle: l.t('askRidersSub'), onTap: () => context.push('/sos/new')),
          ]),
        ]),
        bottomBar: Column(mainAxisSize: MainAxisSize.min, children: [
          FilledButton(onPressed: busy ? null : () => _retry(o), child: busy ? const YmSpinner() : Text(l.t('retry'))),
          TextButton(onPressed: () => _cancel(o), child: Text(l.t('cancelOrder'), style: TextStyle(color: context.muted))),
        ]),
      );
  }

  Widget _ended(L10n l, MechOrder o) => YmScaffold(
        title: l.t('myOrder'),
        body: Center(child: YmEmpty(l.t('st_${o.status.name}'), subtitle: o.cancelReason, icon: Icons.info_outline_rounded)),
        bottomBar: FilledButton(
          onPressed: () {
            ref.read(myOrderProvider.notifier).state = null;
            context.go('/map');
          },
          child: Text(l.t('toMap')),
        ),
      );

  Widget _live(L10n l, MechOrder o) {
    final m = o.mechanic;
    const stages = [OrderStatus.accepted, OrderStatus.onTheWay, OrderStatus.arrived, OrderStatus.inProgress, OrderStatus.completed];
    final idx = stages.indexOf(o.status);
    final eta = (o.status == OrderStatus.accepted || o.status == OrderStatus.onTheWay) && _route != null ? _route!.minutes : null;
    return YmScaffold(
      title: l.t('myOrder'),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (v) async {
            if (v == 'report') {
              final t = await ymPrompt(context, title: l.t('reportProblem'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
              if (t != null) {
                await Backend.report('order', o.id, t);
                if (mounted) ymToast(context, l.t('reportSent'));
              }
            } else if (v == 'cancel') {
              _cancel(o);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'report', child: Text(l.t('reportProblem'))),
            if (o.status != OrderStatus.completed)
              PopupMenuItem(value: 'cancel', child: Text(l.t('cancelOrder'), style: const TextStyle(color: YmColors.sos))),
          ],
        ),
      ],
      body: ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: 240,
          child: YmMap(
            center: m?.point ?? o.point ?? bakuCenter,
            zoom: 14,
            polylines: [
              if (_route != null) YmPolyline(id: 'route', points: _route!.points, color: YmColors.accent),
            ],
            markers: [
              if (o.point != null) YmMarker(id: 'me', point: o.point!, look: 'me', pin: const MePuck(), size: const Size(44, 44)),
              if (m?.point != null) YmMarker(id: 'provider', point: m!.point!, look: 'provider', pin: const ProviderPin(), z: 1),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.xl, YmSpace.page, YmSpace.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.t('st_${o.status.name}'), style: context.text.headlineMedium),
            if (eta != null) ...[
              const SizedBox(height: 4),
              Text('${l.t('arrivesIn')} ${l.eta(eta)}', style: context.text.bodyLarge?.copyWith(color: context.muted)),
            ],
            const SizedBox(height: YmSpace.lg),
            _Stepper(count: stages.length, active: idx),
            if (m != null)
              YmSection(children: [
                YmRow(
                  leading: YmAvatar(m.name, radius: 22, url: m.photoUrl),
                  title: m.name,
                  subtitle: [
                    '★ ${m.rating.toStringAsFixed(1)}',
                    if (m.ordersDone > 0) l.n('ordersDone', m.ordersDone),
                  ].join(' · '),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    YmRoundAction(
                        icon: Icons.chat_bubble_outline_rounded,
                        tooltip: l.t('chat'),
                        onTap: () => openChat(context, ref, 'order', refId: o.id, title: m.name)),
                    if (m.phone != null) ...[
                      const SizedBox(width: 6),
                      YmRoundAction(icon: Icons.call_rounded, onTap: () => callPhone(m.phone)),
                    ],
                  ]),
                  onTap: () => context.push('/mechanic/${m.id}'),
                ),
              ]),
            YmSection(title: l.t('details'), children: [
              YmRow(icon: Icons.build_outlined, title: o.allProblems.map(l.problemName).join(', '), subtitle: o.bikeTitle),
              if (o.landmark?.isNotEmpty == true) YmRow(icon: Icons.place_outlined, title: o.landmark!),
              YmRow(
                icon: Icons.payments_outlined,
                title: o.priceFinal != null ? '${o.priceFinal} ₼' : '~${o.priceAzn} ₼',
                subtitle: o.priceFinal != null ? l.t('finalPriceCash') : l.t('priceNote'),
              ),
            ]),
            if (o.status == OrderStatus.inProgress || o.status == OrderStatus.arrived)
              YmSection(children: [
                YmRow(icon: Icons.local_shipping_outlined, title: l.t('needTowInstead'), onTap: () => context.push('/tow-list')),
              ]),
          ]),
        ),
      ]),
      bottomBar: o.status == OrderStatus.completed
          ? FilledButton(
              onPressed: busy ? null : () => _confirmAndRate(o),
              child: busy ? const YmSpinner() : Text(l.f('confirmPay', {'price': '${o.priceFinal ?? o.priceAzn}'})),
            )
          : null,
    );
  }

  String _mmss(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

class _Radar extends StatefulWidget {
  final String emoji;
  const _Radar({required this.emoji});
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 200,
        height: 200,
        child: AnimatedBuilder(
          animation: c,
          builder: (_, __) => Stack(alignment: Alignment.center, children: [
            for (final k in [0.0, 0.33, 0.66])
              Builder(builder: (_) {
                final v = (c.value + k) % 1;
                return Container(
                  width: 56 + 144 * v,
                  height: 56 + 144 * v,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.ym.accent.withValues(alpha: .10 * (1 - v)),
                    border: Border.all(color: context.ym.accent.withValues(alpha: .7 * (1 - v)), width: 1.5),
                  ),
                );
              }),
            Transform.rotate(
              angle: c.value * 6.2832,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: [context.ym.accent.withValues(alpha: 0), context.ym.accent.withValues(alpha: .35)]),
                ),
              ),
            ),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: context.ym.accent,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: context.ym.accent.withValues(alpha: .5), blurRadius: 18)],
              ),
              alignment: Alignment.center,
              child: Text(widget.emoji, style: const TextStyle(fontSize: 26)),
            ),
          ]),
        ),
      );
}

class _Stepper extends StatelessWidget {
  final int count, active;
  const _Stepper({required this.count, required this.active});
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < count; i++) ...[
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 4,
              decoration: BoxDecoration(
                color: i <= active ? context.ym.text : context.ym.high,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (i < count - 1) const SizedBox(width: 4),
        ],
      ]);
}

class _RateSheet extends ConsumerStatefulWidget {
  final String name;
  const _RateSheet({required this.name});
  @override
  ConsumerState<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends ConsumerState<_RateSheet> {
  int stars = 5;
  final text = TextEditingController();
  final Set<String> tags = {};
  static const tagIds = ['tagFast', 'tagFair', 'tagPolite', 'tagQuality'];
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, 0, YmSpace.page, YmSpace.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.f('rateTitle', {'name': widget.name}), style: context.text.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: YmSpace.lg),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                iconSize: 40,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  setState(() => stars = i);
                },
                icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: i <= stars ? YmColors.accent : context.muted),
              ),
          ]),
          const SizedBox(height: YmSpace.md),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              for (final t in tagIds)
                YmBigTile(
                  icon: switch (t) {
                    'tagFast' => Icons.bolt_rounded,
                    'tagFair' => Icons.payments_rounded,
                    'tagPolite' => Icons.sentiment_satisfied_rounded,
                    _ => Icons.verified_rounded,
                  },
                  label: l.t(t),
                  height: 48,
                  selected: tags.contains(t),
                  onTap: () => setState(() => tags.contains(t) ? tags.remove(t) : tags.add(t)),
                ),
            ],
          ),
          const SizedBox(height: YmSpace.lg),
          YmField(hint: l.t('reviewHint'), ctrl: text, maxLines: 3, minLines: 2),
          const SizedBox(height: YmSpace.lg),
          FilledButton(onPressed: () => Navigator.pop(context, (stars, text.text.trim(), tags.toList())), child: Text(l.t('send'))),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l.t('skip'), style: TextStyle(color: context.muted))),
        ]),
      ),
    );
  }
}

// ═════════════════════════ Mechanic workspace ═════════════════════════

class WorkScreen extends ConsumerStatefulWidget {
  const WorkScreen({super.key});
  @override
  ConsumerState<WorkScreen> createState() => _WorkState();
}

class _WorkState extends ConsumerState<WorkScreen> {
  final Set<String> skipped = {};
  String? claiming;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Realtime is primary; polling is a fallback for flaky networks.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ref.read(mechOnlineProvider)) ref.invalidate(openOrdersProvider);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _accept(MechProfile mp, MechOrder o) async {
    final l = ref.read(l10nProvider);
    setState(() => claiming = o.id);
    final ok = await Backend.claimOrder(o.id, mp.id);
    if (!mounted) return;
    setState(() => claiming = null);
    if (!ok) {
      ymToast(context, l.t('alreadyTaken'));
      ref.invalidate(openOrdersProvider);
      return;
    }
    HapticFeedback.heavyImpact();
    if (!hasSupabase) Demo.openOrders.removeWhere((e) => e.id == o.id);
    ref.read(activeJobProvider.notifier).state = o.copyWith(status: OrderStatus.accepted, mechanicId: mp.id);
    ref.invalidate(openOrdersProvider);
    context.push('/job');
  }

  Future<void> _setRadius(MechProfile mp, double km) async {
    await Repo.setMechanicOnline(mp.id, ref.read(mechOnlineProvider), radiusKm: km);
    ref.invalidate(myMechProvider);
  }

  bool _enablingCalls = false;

  /// A workshop starts taking calls too: workshop + on call.
  Future<void> _enableCalls(MechProfile mp) async {
    final l = ref.read(l10nProvider);
    setState(() => _enablingCalls = true);
    final ok = await Repo.saveMechanicProfile(
      id: mp.id,
      kind: 'both',
      displayName: mp.displayName,
      services: mp.services,
      area: mp.area,
      hours: mp.hours,
      phone: mp.phone,
      note: mp.note,
      photoUrl: mp.photoUrl,
      addr: mp.addr,
    );
    if (!mounted) return;
    setState(() => _enablingCalls = false);
    if (!ok) return ymToast(context, l.t('errNetwork'));
    HapticFeedback.mediumImpact();
    ref.invalidate(myMechProvider);
    ymToast(context, l.t('callsEnabled'));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final mpAsync = ref.watch(myMechProvider);
    final mp = mpAsync.valueOrNull;
    final online = ref.watch(mechOnlineProvider);
    final job = ref.watch(activeJobProvider);
    final ordersAsync = ref.watch(openOrdersProvider);
    final orders = (ordersAsync.valueOrNull ?? const <MechOrder>[]).where((o) => !skipped.contains(o.id)).toList();

    if (mp == null) {
      return YmPage(title: l.t('work'), children: [
        if (mpAsync.isLoading) const YmSkeleton(height: 120)
        else YmEmpty(l.t('setupMechTitle'), subtitle: l.t('setupMechBody'), icon: Icons.build_outlined, actionLabel: l.t('setupMech'), onAction: () => context.push('/mechanic/edit')),
      ]);
    }

    return YmPage(
      title: l.t('work'),
      subtitle: mp.displayName,
      onRefresh: () async {
        ref.invalidate(myMechProvider);
        ref.invalidate(openOrdersProvider);
      },
      actions: [
        IconButton(icon: const Icon(Icons.tune_rounded), tooltip: l.t('editProfile'), onPressed: () => context.push('/mechanic/edit')),
      ],
      children: [
        if (!mp.approved) ...[
          YmNotice(mp.statusReason ?? l.t('mstatusBody_${mp.status}'), tone: mp.status == 'review' ? YmTone.warn : YmTone.danger),
        ] else
          YmSection(children: [
            YmRow(icon: Icons.inventory_2_outlined, title: l.t('myParts'), subtitle: l.t('myPartsSub'), onTap: () => context.push('/my-parts')),
          ]),
        if (!mp.approved)
          const SizedBox.shrink()
        else if (mp.kind == 'garage') ...[
          // A workshop: riders ride over, it takes no calls.
          YmAppear(
            child: YmCard(children: [
              Row(children: [
                const YmLeadingIcon(Icons.store_mall_directory_outlined),
                const SizedBox(width: 12),
                Expanded(child: Text(l.t('garageModeTitle'), style: context.text.titleMedium)),
              ]),
              Text(l.t('garageModeBody'), style: TextStyle(fontSize: 13.5, color: context.muted, height: 1.4)),
              YmBtn(l.t('enableCalls'), kind: YmBtnKind.accent, block: true, busy: _enablingCalls, onTap: _enablingCalls ? null : () => _enableCalls(mp)),
            ]),
          ),
          if (job != null) ...[
            YmCaption(l.t('currentJob')),
            _OrderCard(order: job, title: l.t('st_${job.status.name}'), action: (l.t('open'), () => context.push('/job'))),
          ],
        ] else ...[
          YmSection(children: [
            YmSwitchRow(
              title: online ? l.t('youAreOnline') : l.t('youAreOffline'),
              subtitle: online ? l.t('onlineHint') : l.t('goOnlineHint'),
              value: online,
              onChanged: (v) => setMechOnline(ref, v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.t('maxRadius'), style: context.text.labelMedium),
                const SizedBox(height: 8),
                YmSegmented<double>(
                  value: mp.radiusKm,
                  onChanged: (v) => _setRadius(mp, v),
                  options: [for (final r in const [5.0, 10.0, 25.0]) (r, '${r.toStringAsFixed(0)} ${unitLabel('km')}')],
                ),
              ]),
            ),
          ]),
          if (job != null) ...[
            YmCaption(l.t('currentJob')),
            _OrderCard(
              order: job,
              title: l.t('st_${job.status.name}'),
              action: (l.t('open'), () => context.push('/job')),
            ),
          ],
          YmCaption(l.t('incoming'), trailing: ordersAsync.isLoading ? const YmSpinner(size: 14) : null),
          if (!online)
            YmEmpty(l.t('offlineInbox'), icon: Icons.power_settings_new_rounded)
          else if (ordersAsync.hasError)
            YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(openOrdersProvider))
          else if (orders.isEmpty)
            YmEmpty(l.t('noOrdersYet'), subtitle: l.t('noOrdersYetSub'), icon: Icons.inbox_outlined)
          else
            for (final (i, o) in orders.indexed)
              YmAppear(
                key: ValueKey(o.id),
                index: i,
                child: Padding(
                padding: const EdgeInsets.only(bottom: YmSpace.md),
                child: _OrderCard(
                  order: o,
                  busy: claiming == o.id,
                  action: (l.t('accept'), job != null ? null : () => _accept(mp, o)),
                  secondary: (l.t('skip'), () => setState(() => skipped.add(o.id))),
                ),
              ),
              ),
        ],
      ],
    );
  }
}

class _OrderCard extends ConsumerWidget {
  final MechOrder order;
  final String? title;
  final (String, VoidCallback?) action;
  final (String, VoidCallback)? secondary;
  final bool busy;
  const _OrderCard({required this.order, this.title, required this.action, this.secondary, this.busy = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final o = order;
    return Container(
      padding: const EdgeInsets.all(YmSpace.lg),
      decoration: BoxDecoration(color: context.ym.raised, borderRadius: BorderRadius.circular(YmRadii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Color.alphaBlend(engineColor(context, engineOf(o.allProblems) ?? 'petrol').withValues(alpha: .16), context.ym.surface),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(engineEmoji(engineOf(o.allProblems)), style: const TextStyle(fontSize: 19)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title ?? o.allProblems.map(l.problemName).join(', '),
                style: context.text.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          Text('~${o.priceFinal ?? o.priceAzn} ₼', style: ymDisplay(context, 20)),
        ]),
        const SizedBox(height: 6),
        YmMeta([
          if (o.distKm != null) fmtKm(o.distKm!),
          l.ago(o.createdAt),
          o.bikeTitle,
          if (title != null) o.allProblems.map(l.problemName).join(', '),
        ]),
        if (o.comment?.isNotEmpty == true) ...[
          const SizedBox(height: 8),
          Text(o.comment!, style: context.text.bodyMedium),
        ],
        const SizedBox(height: YmSpace.lg),
        Row(children: [
          if (secondary != null) ...[
            Expanded(child: OutlinedButton(onPressed: secondary!.$2, child: Text(secondary!.$1))),
            const SizedBox(width: YmSpace.sm),
          ],
          Expanded(
            child: FilledButton(onPressed: busy ? null : action.$2, child: busy ? const YmSpinner() : Text(action.$1)),
          ),
        ]),
      ]),
    );
  }
}

/// Mechanic's accepted order: route, contact, status steps, final price.
class JobScreen extends ConsumerStatefulWidget {
  const JobScreen({super.key});
  @override
  ConsumerState<JobScreen> createState() => _JobState();
}

class _JobState extends ConsumerState<JobScreen> {
  Contact? rider;
  RouteInfo? route;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = ref.read(activeJobProvider);
    if (j == null) return;
    final c = await Repo.orderContact(j.id);
    final me = ref.read(locationProvider);
    final r = (me != null && j.point != null) ? await fetchRoute(me, j.point!) : null;
    if (mounted) {
      setState(() {
        rider = c;
        route = r;
      });
    }
  }

  Future<void> _advance(MechOrder j) async {
    final l = ref.read(l10nProvider);
    final next = switch (j.status) {
      OrderStatus.accepted => OrderStatus.onTheWay,
      OrderStatus.onTheWay => OrderStatus.arrived,
      OrderStatus.arrived => OrderStatus.inProgress,
      OrderStatus.inProgress => OrderStatus.completed,
      _ => null,
    };
    if (next == null) return;
    int? price;
    if (next == OrderStatus.completed) {
      final s = await ymPrompt(context, title: l.t('finalPrice'), hint: '25', confirm: l.t('finish'), cancel: l.t('back'), keyboard: TextInputType.number);
      if (s == null) return;
      price = int.tryParse(s.replaceAll(RegExp(r'\D'), ''));
      if (price == null || price > 5000) {
        if (mounted) ymToast(context, l.t('errPriceRange'));
        return;
      }
    }
    setState(() => busy = true);
    final ok = await Backend.setOrderStatus(j.id, next.name, priceFinal: price);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      ymToast(context, l.t('errNetwork'));
      return;
    }
    HapticFeedback.mediumImpact();
    ref.read(activeJobProvider.notifier).state = j.copyWith(status: next, priceFinal: price);
  }

  Future<void> _cancel(MechOrder j) async {
    final l = ref.read(l10nProvider);
    final reason = await ymPrompt(context, title: l.t('cancelReason'), hint: l.t('cancelReasonHint'), confirm: l.t('cancelOrder'), cancel: l.t('back'));
    if (reason == null) return;
    // Mechanic cancellation re-opens the search with priority (§11).
    ref.read(liveSyncProvider).droppedOrder(j.id);
    final ok = await Backend.releaseOrder(j.id, reason);
    if (!mounted) return;
    if (!ok) return ymToast(context, l.t('errNetwork'));
    ref.read(activeJobProvider.notifier).state = null;
    ref.invalidate(openOrdersProvider);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final j = ref.watch(activeJobProvider);
    final me = ref.watch(locationProvider);
    if (j == null) {
      return YmScaffold(title: l.t('currentJob'), body: Center(child: YmEmpty(l.t('noActiveJob'), icon: Icons.check_circle_outline_rounded)));
    }
    final nextLabel = switch (j.status) {
      OrderStatus.accepted => l.t('actOnTheWay'),
      OrderStatus.onTheWay => l.t('actArrived'),
      OrderStatus.arrived => l.t('actStart'),
      OrderStatus.inProgress => l.t('actFinish'),
      _ => null,
    };
    return YmScaffold(
      title: l.t('currentJob'),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (v) => v == 'cancel' ? _cancel(j) : context.push('/tow-list'),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'tow', child: Text(l.t('recommendTow'))),
            // The server lets a mechanic drop a job only before the repair starts.
            if (const [OrderStatus.accepted, OrderStatus.onTheWay, OrderStatus.arrived].contains(j.status))
              PopupMenuItem(value: 'cancel', child: Text(l.t('cancelOrder'), style: const TextStyle(color: YmColors.sos))),
          ],
        ),
      ],
      body: ListView(padding: EdgeInsets.zero, children: [
        if (j.point != null)
          SizedBox(
            height: 220,
            child: YmMap(
              center: j.point!,
              zoom: 14,
              polylines: [
                if (route != null) YmPolyline(id: 'route', points: route!.points, color: YmColors.accent),
              ],
              markers: [
                YmMarker(id: 'dest', point: j.point!, look: 'dest', pin: const DestPin(), size: const Size(44, 44), anchor: destAnchor),
                if (me != null) YmMarker(id: 'me', point: me, look: 'me', pin: const MePuck(), size: const Size(44, 44), z: 1),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.xl, YmSpace.page, YmSpace.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.t('st_${j.status.name}'), style: context.text.headlineMedium),
            if (route != null) ...[
              const SizedBox(height: 4),
              Text('${fmtKm(route!.km)} · ${l.eta(route!.minutes)}', style: context.text.bodyLarge?.copyWith(color: context.muted)),
            ],
            if (j.status == OrderStatus.completed) ...[
              const SizedBox(height: YmSpace.md),
              YmNotice(l.t('waitingRiderConfirm'), tone: YmTone.neutral),
            ],
            YmSection(children: [
              YmRow(
                leading: YmAvatar(rider?.name ?? '?', radius: 20),
                title: rider?.name ?? l.t('rider'),
                subtitle: rider?.phone == null ? l.t('noPhone') : fmtPhone(rider?.phone),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  YmRoundAction(
                      icon: Icons.chat_bubble_outline_rounded,
                      tooltip: l.t('chat'),
                      onTap: () => openChat(context, ref, 'order', refId: j.id, title: rider?.name ?? l.t('rider'))),
                  if (rider?.phone != null) ...[
                    const SizedBox(width: 6),
                    YmRoundAction(icon: Icons.call_rounded, onTap: () => callPhone(rider?.phone)),
                  ],
                ]),
              ),
              if (j.point != null) YmRow(icon: Icons.map_outlined, title: 'Google Maps', onTap: () => openNav(j.point!)),
              if (j.point != null) YmRow(icon: Icons.navigation_outlined, title: 'Waze', onTap: () => openNav(j.point!, waze: true)),
            ]),
            YmSection(title: l.t('details'), children: [
              YmRow(icon: Icons.build_outlined, title: j.allProblems.map(l.problemName).join(', '), subtitle: j.bikeTitle),
              if (j.landmark?.isNotEmpty == true) YmRow(icon: Icons.place_outlined, title: j.landmark!),
              if (j.comment?.isNotEmpty == true) YmRow(icon: Icons.notes_rounded, title: j.comment!),
              YmRow(icon: Icons.payments_outlined, title: j.priceFinal != null ? '${j.priceFinal} ₼' : '~${j.priceAzn} ₼', subtitle: l.t('cashOnly')),
            ]),
          ]),
        ),
      ]),
      bottomBar: nextLabel == null
          ? null
          : FilledButton(onPressed: busy ? null : () => _advance(j), child: busy ? const YmSpinner() : Text(nextLabel)),
    );
  }
}

/// Mechanic page editor (register or edit) as a full page.
class MechanicEditScreen extends StatelessWidget {
  const MechanicEditScreen({super.key});
  @override
  Widget build(BuildContext context) => const YmSheetPage(child: MasterForm(asPage: true));
}
