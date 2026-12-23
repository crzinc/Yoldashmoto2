import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import '../core/map_view.dart';
import '../core/models.dart';
import '../core/realtime.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/social.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'billing.dart' show openBilling;
import 'directory_tow.dart' show showMasterSheet, showTowSheet;
import 'sos.dart' show showSosForm, showMySos, showOtherSos;
import 'social.dart' show friendMarkers, showRiderSheet;

/// "No emergency contacts" banner closed for this app session.
final _contactsNudgeHidden = StateProvider<bool>((_) => false);

/// Home map (demo `#pane-map`): brand bar + banners on top, map tools and
/// legend bottom-left, SOS FAB bottom-right. Marker taps open sheets.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});
  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final ctl = YmMapController();
  bool _centered = false;
  String? _sel;

  void _locate() {
    final l = ref.read(l10nProvider);
    final p = ref.read(locationProvider);
    if (p == null) {
      // Ask again (shows the system dialog if still allowed), otherwise
      // open the GPS switch / app permissions; resume restarts tracking.
      ref.read(liveSyncProvider).ensureLocation();
      if (ref.read(locationDeniedProvider)) openLocationFix();
      return;
    }
    ctl.move(p, 15);
    ymToast(context, '${l.t('myLocationIs')}: ${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)}');
  }

  Future<void> _open(String id, Future<void> Function() sheet) async {
    setState(() => _sel = id);
    await sheet();
    if (mounted) setState(() => _sel = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final session = ref.watch(sessionProvider);
    final myPhoto = ref.watch(profilePhotoProvider);
    final me = ref.watch(locationProvider);
    final denied = ref.watch(locationDeniedProvider);
    final feed = ref.watch(sosFeedProvider);
    final mySos = ref.watch(mySosProvider);
    final order = ref.watch(myOrderProvider);
    final radius = ref.watch(settingsProvider.select((s) => s.sosRadiusKm));
    final noContacts = ref.watch(settingsProvider.select((s) => s.crashOn)) &&
        ref.watch(emergencyContactsProvider).isEmpty &&
        !ref.watch(_contactsNudgeHidden);
    final mechs = ref.watch(mechanicsProvider).valueOrNull ?? const <MechanicInfo>[];
    final tows = ref.watch(towProvider).valueOrNull ?? const <TowInfo>[];
    final social = ref.watch(socialProvider);
    final friends = social.hasFriends ? ref.watch(friendsLiveProvider).valueOrNull ?? const <LiveRider>[] : const <LiveRider>[];

    ref.listen<LatLng?>(locationProvider, (prev, next) {
      if (next != null && !_centered) {
        _centered = true;
        ctl.move(next, AppConfig.showcase ? 13 : 14);
      }
    });
    // SOS just sent: fly to it so the rider sees their signal on the map.
    ref.listen<SosEvent?>(mySosProvider, (prev, next) {
      if (next != null && prev?.id != next.id) {
        _centered = true;
        ctl.move(next.point, 16);
      }
    });

    final online = mechs.where((m) => m.online).length;
    final nearest = ([...feed]..sort((a, b) => (a.distKm ?? 99).compareTo(b.distKm ?? 99))).take(3);

    return Scaffold(
      body: Stack(children: [
        YmMap(
          controller: ctl,
          center: me ?? bakuCenter,
          zoom: AppConfig.showcase ? 13 : 14,
          // Keeps the Google logo clear of the map tools and the legend.
          padding: const EdgeInsets.only(left: 72, bottom: 56),
          circles: [
            if (me != null)
              YmCircle(
                id: 'radius',
                center: me,
                radiusM: radius * 1000,
                fill: p.accent.withValues(alpha: .12),
                stroke: p.accent,
              ),
          ],
          markers: [
            for (final m in mechs)
              if (m.point != null)
                YmMarker(
                  id: 'm:${m.id}',
                  point: m.point!,
                  look: 'master:${_sel == m.id}',
                  pin: MasterPin(selected: _sel == m.id),
                  photo: m.photoUrl,
                  photoPin: (i) => PhotoPin(image: i, ring: _sel == m.id ? p.accent : p.ink, size: 38, radius: 11),
                  z: 1,
                  onTap: () => _open(m.id, () => showMasterSheet(context, m)),
                ),
            for (final t in tows)
              if (t.point != null)
                YmMarker(
                  id: 't:${t.id}',
                  point: t.point!,
                  look: 'tow:${t.availableNow}:${_sel == t.id}',
                  pin: TowPin(free: t.availableNow, selected: _sel == t.id),
                  size: const Size(44, 40),
                  z: 1,
                  onTap: () => _open(t.id, () => showTowSheet(context, t)),
                ),
            ...friendMarkers(context, friends, (r) {
              ctl.move(r.point!, 16);
              showRiderSheet(context, ref, r);
            }),
            if (order?.mechanic?.point != null && order!.status.hasMechanic)
              YmMarker(id: 'provider', point: order.mechanic!.point!, look: 'provider', pin: const ProviderPin(), z: 2),
            for (final s in feed)
              YmMarker(
                id: 's:${s.id}',
                point: s.point,
                look: 'sos:${_sel == s.id}',
                pin: SosPin(selected: _sel == s.id),
                size: const Size(68, 68),
                z: 3,
                onTap: () => _open(s.id, () => showOtherSos(context, s.id)),
              ),
            if (mySos != null)
              YmMarker(
                id: 'my-sos',
                point: mySos.point,
                look: 'sos:false',
                pin: const SosPin(),
                size: const Size(68, 68),
                z: 4,
                onTap: () => showMySos(context),
              ),
            if (me != null)
              YmMarker(
                id: 'me',
                point: me,
                look: 'me',
                pin: const MePuck(),
                photo: myPhoto,
                photoPin: (i) => PhotoPin(image: i, ring: p.blue),
                size: const Size(44, 44),
                z: 5,
              ),
          ],
        ),

        // ── Top: brand bar + banners ──
        Positioned(
          left: 12,
          right: 12,
          top: MediaQuery.of(context).padding.top + 10,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _BrandBar(text: l.t('onlineMechs').replaceAll('{n}', '$online')),
            if (denied) ...[
              const SizedBox(height: 8),
              _Banner(color: p.blue, title: l.t('locationOff'), sub: l.t('locationOffTap'), onTap: _locate),
            ],
            if (noContacts && mySos == null) ...[
              const SizedBox(height: 8),
              _Banner(
                color: p.sos,
                title: l.t('noContactsTitle'),
                sub: l.t('noContactsSub'),
                action: (l.t('addContact'), () => context.push('/contacts')),
                trailing: IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l.t('close'),
                  icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                  onPressed: () => ref.read(_contactsNudgeHidden.notifier).state = true,
                ),
              ),
            ],
            if (mySos != null) ...[
              const SizedBox(height: 8),
              _Banner(
                mine: true,
                color: p.sos,
                title: l.f('youCalledHelp', {'type': mySos.allProblems.map(l.sosType).join(', ')}),
                sub: mySos.responders > 0 ? l.n('respondersComing', mySos.responders) : l.t('waitingReply'),
                action: (l.t('more'), () => showMySos(context)),
              ),
            ],
            if (order != null) ...[
              const SizedBox(height: 8),
              _Banner(
                color: p.accent,
                title: l.f('orderBanner', {'status': l.t('st_${order.status.name}')}),
                sub: [order.allProblems.map(l.problemName).join(', '), order.mechanic?.name].whereType<String>().join(' · '),
                action: (l.t('more'), () => context.push('/call/track')),
              ),
            ],
            if (session.role == UserRole.mechanic) ...[const SizedBox(height: 8), const _WorkBanner()],
            if (session.role == UserRole.tow) ...[const SizedBox(height: 8), const _TowBanner()],
            for (final s in nearest) ...[
              const SizedBox(height: 8),
              _Banner(
                color: p.sos,
                title: '${L10n.sosEmoji(s.problemId)} ${s.allProblems.map(l.sosType).join(', ')}',
                sub: [
                  fmtKm(s.distKm ?? 0),
                  l.ago(s.createdAt),
                  l.f('nComing', {'n': '${s.responders}'}),
                  if (s.comment?.isNotEmpty == true) s.comment!,
                ].join(' · '),
                action: (l.t('help'), () => showOtherSos(context, s.id)),
                accentAction: true,
              ),
            ],
          ]),
        ),

        // ── Map tools (bottom-left) ──
        Positioned(
          left: 16,
          bottom: 24,
          child: Column(children: [
            if (session.isAdmin) ...[
              YmMapButton(icon: Icons.admin_panel_settings_outlined, tooltip: l.t('adminPanel'), onTap: () => context.push('/admin')),
              const SizedBox(height: 8),
            ],
            YmMapButton(
                icon: social.ride != null ? Icons.route_rounded : Icons.group_rounded,
                tooltip: l.t(social.ride != null ? 'rideTitle' : 'socFriends'),
                onTap: () => context.push(social.ride != null ? '/ride' : '/friends')),
            const SizedBox(height: 8),
            YmMapButton(icon: Icons.bolt_rounded, tooltip: l.t('crashTest'), onTap: () => context.push('/crash?test=1')),
            const SizedBox(height: 8),
            YmMapButton(icon: Icons.my_location_rounded, tooltip: l.t('myLocation'), onTap: _locate),
          ]),
        ),

        // ── Legend ──
        Positioned(
          left: 72,
          right: 116,
          bottom: 28,
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            _LegendChip(label: l.t('lgMaster'), swatch: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(3), border: Border.all(color: p.ink, width: 2))),
            _LegendChip(label: l.t('lgTow'), swatch: BoxDecoration(color: p.blue, borderRadius: BorderRadius.circular(3))),
            _LegendChip(label: l.t('lgSos'), swatch: BoxDecoration(color: p.sos, borderRadius: BorderRadius.circular(3))),
          ]),
        ),

        // ── SOS FAB ──
        Positioned(
          right: 16,
          bottom: 16,
          child: SosButton(
            caption: mySos != null ? l.t('fabActive') : l.t('fabHelp'),
            onTap: () => mySos != null ? showMySos(context) : showSosForm(context),
          ),
        ),
        if (!hasSupabase && !AppConfig.showcase)
          Positioned(
            right: 16,
            bottom: 112,
            child: YmStatusPill(l.t('demoBadge'), kind: YmPillKind.busy),
          ),
      ]),
    );
  }
}

List<BoxShadow> _shadow(BuildContext c) =>
    [BoxShadow(color: Colors.black.withValues(alpha: c.isDark ? .5 : .16), blurRadius: 20, offset: const Offset(0, 6))];

class _BrandBar extends StatelessWidget {
  final String text;
  const _BrandBar({required this.text});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), boxShadow: _shadow(context)),
      child: Row(children: [
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'YOLDAŞ'),
            TextSpan(text: '·', style: TextStyle(color: p.accent)),
            const TextSpan(text: 'MOTO'),
          ]),
          style: TextStyle(fontFamily: YmFonts.display, fontWeight: FontWeight.w700, fontSize: 20, letterSpacing: 1, color: p.ink),
        ),
        const Spacer(),
        YmDot(p.ok, size: 8),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 12.5, color: p.muted)),
      ]),
    );
  }
}

/// Demo `.banner`: surface card with a 5px colored left edge; `mine` = red.
class _Banner extends StatelessWidget {
  final Color color;
  final String title, sub;
  final (String, VoidCallback)? action;
  final bool mine, accentAction;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _Banner(
      {required this.color,
      required this.title,
      required this.sub,
      this.action,
      this.mine = false,
      this.accentAction = false,
      this.onTap,
      this.trailing});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final fg = mine ? p.onSos : p.ink;
    return GestureDetector(
      onTap: onTap ?? action?.$2,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: mine ? p.sos : p.surface, borderRadius: BorderRadius.circular(14), boxShadow: _shadow(context)),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 5, color: mine ? p.onSos : color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg)),
                      const SizedBox(height: 1),
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: fg.withValues(alpha: .85))),
                    ]),
                  ),
                  if (trailing != null) trailing!,
                  if (action != null) ...[
                    const SizedBox(width: 10),
                    mine
                        ? _InvertedBtn(label: action!.$1, onTap: action!.$2)
                        : YmBtn(action!.$1, small: true, kind: accentAction ? YmBtnKind.accent : YmBtnKind.ink, onTap: action!.$2),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _InvertedBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _InvertedBtn({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: context.ym.onSos,
        borderRadius: BorderRadius.circular(YmRadii.sm),
        child: InkWell(
          borderRadius: BorderRadius.circular(YmRadii.sm),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: context.ym.sos)),
          ),
        ),
      );
}

class _LegendChip extends StatelessWidget {
  final String label;
  final BoxDecoration swatch;
  const _LegendChip({required this.label, required this.swatch});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: context.ym.surface, borderRadius: BorderRadius.circular(999), boxShadow: _shadow(context)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: swatch),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Mechanic: online toggle + open orders count.
class _WorkBanner extends ConsumerWidget {
  const _WorkBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final mp = ref.watch(myMechProvider).valueOrNull;
    final online = ref.watch(mechOnlineProvider);
    final n = (ref.watch(openOrdersProvider).valueOrNull ?? const []).length;
    final job = ref.watch(activeJobProvider);
    if (mp == null) {
      return _Banner(color: p.accent, title: l.t('setupMechTitle'), sub: l.t('setupMechBody'), action: (l.t('setupMech'), () => context.push('/mechanic/edit')));
    }
    if (mp.status == 'unpaid') {
      // Page waits for the subscription (Google Play, free trial if offered).
      return _Banner(
          color: p.accent,
          title: l.t('billTileStart'),
          sub: l.t('billTileStartSub'),
          action: (l.t('openPageFree'), () => openBilling(context, 'mechanic')));
    }
    if (!mp.approved) {
      return _Banner(color: p.sos, title: l.t('mstatus_${mp.status}'), sub: mp.statusReason ?? l.t('billSuspended'));
    }
    if (job != null) {
      return _Banner(color: p.accent, title: l.t('st_${job.status.name}'), sub: job.allProblems.map(l.problemName).join(', '), action: (l.t('more'), () => context.push('/job')));
    }
    if (mp.kind == 'garage') {
      return _Banner(color: p.ok, title: l.t('garageModeTitle'), sub: l.t('garageBannerSub'), onTap: () => context.push('/work'));
    }
    return _Banner(
      color: online ? p.ok : p.line,
      title: l.f('workBanner', {'n': '$n'}),
      sub: online ? l.t('workBannerOn') : l.t('workBannerOff'),
      onTap: () => context.push('/work'),
      trailing: Switch(value: online, onChanged: (v) => setMechOnline(ref, v)),
    );
  }
}

/// Tow operator: availability toggle.
class _TowBanner extends ConsumerWidget {
  const _TowBanner();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final t = ref.watch(myTowProvider).valueOrNull;
    if (t == null) {
      return _Banner(color: p.blue, title: l.t('towFormTitleNew'), sub: l.t('towCtaNew'), action: (l.t('openPage'), () => context.push('/tow/edit')));
    }
    if (t.suspended) return _Banner(color: p.sos, title: t.name, sub: l.t('billSuspended'));
    if (!t.verified) {
      return _Banner(
          color: p.accent,
          title: l.t('billTileStart'),
          sub: l.t('billTileStartSub'),
          action: (l.t('openPageFree'), () => openBilling(context, 'tow')));
    }
    return _Banner(
      color: t.availableNow ? p.ok : p.line,
      title: t.name,
      sub: t.availableNow ? l.t('towBannerFree') : l.t('towBannerBusy'),
      trailing: Switch(
        value: t.availableNow,
        onChanged: (v) async {
          await Repo.setTowAvailable(t.id, v, at: ref.read(locationProvider));
          ref.invalidate(myTowProvider);
          ref.invalidate(towProvider);
        },
      ),
    );
  }
}

/// Toggles mechanic availability on the server with my position.
Future<void> setMechOnline(WidgetRef ref, bool v) async {
  final mp = ref.read(myMechProvider).valueOrNull;
  // Workshops take no calls: riders ride to them.
  if (mp == null || !mp.approved || mp.kind == 'garage') return;
  ref.read(mechOnlineProvider.notifier).state = v;
  final ok = await Repo.setMechanicOnline(mp.id, v, at: ref.read(locationProvider));
  if (!ok) ref.read(mechOnlineProvider.notifier).state = !v;
  // The cached profile still has the old `online`; the periodic refresh
  // would otherwise flip the switch back.
  if (ok) ref.invalidate(myMechProvider);
  ref.invalidate(openOrdersProvider);
}
