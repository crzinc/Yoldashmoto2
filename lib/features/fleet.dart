import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:share_plus/share_plus.dart';
import '../core/backend.dart';
import '../core/fleet.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import '../core/map_view.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

// Fleet section (/fleet): the agency owner's live map of their own
// couriers with crash / SOS alerts, km reports and a leaderboard; the
// courier's shift switch, own stats, badges and the same leaderboard.

String _km(double v) => v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String _hours(L10n l, int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
  return h > 0 ? l.f('flHm', {'h': '$h', 'm': '$m'}) : l.f('flM', {'m': '$m'});
}

/// Report / leaderboard periods: days back including today.
const _periods = [(1, 'flToday'), (7, 'flWeek'), (30, 'flMonth')];

Color _medal(int rank) => switch (rank) {
      1 => const Color(0xFFFFCB03),
      2 => const Color(0xFFB8C2D6),
      _ => const Color(0xFFD08A4E),
    };

class FleetScreen extends ConsumerWidget {
  const FleetScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final info = ref.watch(fleetProvider);
    return info.when(
      loading: () => YmScaffold(title: l.t('flTitle'), body: const Center(child: YmSpinner())),
      error: (_, __) => YmScaffold(
        title: l.t('flTitle'),
        body: YmEmpty(l.t('flLoadErr'),
            icon: Icons.cloud_off_rounded, actionLabel: l.t('flRetry'), onAction: () => ref.invalidate(fleetProvider)),
      ),
      data: (f) => switch (f.role) {
        FleetRole.owner => _OwnerView(info: f),
        FleetRole.courier => _CourierView(info: f),
        FleetRole.none => const _StartView(),
      },
    );
  }
}

/// Keyless preview only: flip between the two sides of a fleet.
class _DemoSwitch extends ConsumerWidget {
  final FleetRole role;
  const _DemoSwitch(this.role);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FleetRepo.demo) return const SizedBox.shrink();
    final l = ref.watch(l10nProvider);
    return Row(children: [
      YmTag('DEMO', color: context.ym.blue),
      const SizedBox(width: 8),
      Expanded(
        child: YmSegmented<FleetRole>(
          options: [(FleetRole.owner, l.t('flOwnerSide')), (FleetRole.courier, l.t('flCourierSide'))],
          value: role,
          onChanged: (r) {
            FleetRepo.demoSwitch(r);
            ref.invalidate(fleetProvider);
          },
        ),
      ),
    ]);
  }
}

// ───────────────────────────── Start ─────────────────────────────

class _StartView extends ConsumerWidget {
  const _StartView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    Widget feature(IconData i, String t, String s) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(11)),
            child: Icon(i, size: 20, color: p.onAccent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text(s, style: const TextStyle(color: YmColors.welcomeMuted, fontSize: 13, height: 1.35)),
            ]),
          ),
        ]);
    return YmScaffold(
      title: l.t('flTitle'),
      body: ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(YmRadii.xl),
            gradient: const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF172E6B), Color(0xFF03060F)]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.upper(l.t('flKicker')),
                style: TextStyle(color: p.accent, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1.2)),
            const SizedBox(height: 8),
            Text(context.upper(l.t('flHero')), style: ymDisplay(context, 26, color: Colors.white, w: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(l.t('flHeroSub'), style: const TextStyle(color: YmColors.welcomeMuted, fontSize: 14, height: 1.4)),
            const SizedBox(height: 18),
            feature(Icons.map_rounded, l.t('flF1'), l.t('flF1s')),
            const SizedBox(height: 14),
            feature(Icons.car_crash_rounded, l.t('flF2'), l.t('flF2s')),
            const SizedBox(height: 14),
            feature(Icons.bar_chart_rounded, l.t('flF3'), l.t('flF3s')),
            const SizedBox(height: 14),
            feature(Icons.emoji_events_rounded, l.t('flF4'), l.t('flF4s')),
          ]),
        ),
        const SizedBox(height: 16),
        _ChoiceCard(
          icon: Icons.business_center_rounded,
          title: l.t('flIOwn'),
          sub: l.t('flIOwnSub'),
          onTap: () => showYmSheet(context, const _CreateSheet()),
        ),
        const SizedBox(height: 12),
        _ChoiceCard(
          icon: Icons.delivery_dining_rounded,
          title: l.t('flIRide'),
          sub: l.t('flIRideSub'),
          onTap: () => showYmSheet(context, const _JoinSheet()),
        ),
        const SizedBox(height: 16),
        YmNote(l.t('flPrivacy')),
      ]),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  const _ChoiceCard({required this.icon, required this.title, required this.sub, required this.onTap});
  @override
  Widget build(BuildContext context) => YmCard(
        onTap: onTap,
        children: [
          Row(children: [
            YmLeadingIcon(icon, color: context.ym.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 3),
                Text(sub, style: context.text.bodySmall),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: context.muted),
          ]),
        ],
      );
}

class _CreateSheet extends ConsumerStatefulWidget {
  const _CreateSheet();
  @override
  ConsumerState<_CreateSheet> createState() => _CreateSheetState();
}

class _CreateSheetState extends ConsumerState<_CreateSheet> {
  final name = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final l = ref.read(l10nProvider);
    final n = name.text.trim();
    if (n.length < 2) return ymToast(context, l.t('flNameShort'));
    setState(() => busy = true);
    final code = await FleetRepo.create(n);
    if (!mounted) return;
    setState(() => busy = false);
    if (code == null) return ymToast(context, l.t('flFailed'));
    ref.invalidate(fleetProvider);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      YmH1(l.t('flCreate'), size: 24),
      Text(l.t('flCreateSub'), style: context.text.bodyMedium?.copyWith(color: context.muted)),
      YmField(hint: l.t('flNameHint'), label: l.t('flName'), ctrl: name, maxLength: 60, autofocus: true),
      YmBtn(l.t('flCreateBtn'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: _go),
    ]);
  }
}

class _JoinSheet extends ConsumerStatefulWidget {
  const _JoinSheet();
  @override
  ConsumerState<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends ConsumerState<_JoinSheet> {
  final code = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final l = ref.read(l10nProvider);
    final c = code.text.trim();
    if (c.length < 4) return ymToast(context, l.t('flCodeShort'));
    setState(() => busy = true);
    final r = await FleetRepo.join(c);
    if (!mounted) return;
    setState(() => busy = false);
    switch (r) {
      case FleetJoin.ok:
        ref.invalidate(fleetProvider);
        Navigator.pop(context);
        ymToast(context, l.t('flJoined'));
      case FleetJoin.notFound:
        ymToast(context, l.t('flNoCode'));
      case FleetJoin.already:
        ymToast(context, l.t('flAlready'));
      case FleetJoin.limited:
        ymToast(context, l.t('flLimited'));
      case FleetJoin.failed:
        ymToast(context, l.t('flFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      YmH1(l.t('flJoin'), size: 24),
      Text(l.t('flJoinSub'), style: context.text.bodyMedium?.copyWith(color: context.muted)),
      YmField(
        hint: 'YM7K2Q9D',
        label: l.t('flCode'),
        ctrl: code,
        maxLength: 12,
        autofocus: true,
        formatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
          TextInputFormatter.withFunction((_, v) => v.copyWith(text: v.text.toUpperCase())),
        ],
      ),
      YmNote(l.t('flJoinConsent')),
      YmBtn(l.t('flJoinBtn'), kind: YmBtnKind.accent, block: true, busy: busy, onTap: _go),
    ]);
  }
}

// ───────────────────────────── Owner ─────────────────────────────

class _OwnerView extends ConsumerStatefulWidget {
  final FleetInfo info;
  const _OwnerView({required this.info});
  @override
  ConsumerState<_OwnerView> createState() => _OwnerViewState();
}

class _OwnerViewState extends ConsumerState<_OwnerView> {
  int tab = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    // Positions refresh every 15 s while the owner looks at the fleet.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) ref.invalidate(fleetLiveProvider);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final live = ref.watch(fleetLiveProvider);
    final alerts = live.valueOrNull?.where((c) => c.alert != null).length ?? 0;
    final tabs = [
      (Icons.map_outlined, l.t('flTabMap')),
      (Icons.bar_chart_rounded, l.t('flTabReport')),
      (Icons.emoji_events_outlined, l.t('flTabBoard')),
      (Icons.group_outlined, l.t('flTabTeam')),
    ];
    return YmScaffold(
      title: widget.info.name ?? l.t('flTitle'),
      body: Column(children: [
        SizedBox(height: FleetRepo.demo ? 8 : 4),
        if (FleetRepo.demo)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: YmSpace.page), child: _DemoSwitch(widget.info.role)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
          child: Row(children: [
            for (final (i, t) in tabs.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _Tab(
                  icon: t.$1,
                  label: t.$2,
                  selected: tab == i,
                  badge: i == 0 ? alerts : 0,
                  onTap: () => setState(() => tab = i),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: switch (tab) {
            0 => _LiveTab(live: live),
            1 => const _ReportTab(),
            2 => ListView(padding: const EdgeInsets.all(YmSpace.page), children: const [FleetBoard()]),
            _ => _TeamTab(info: widget.info, live: live.valueOrNull ?? const []),
          },
        ),
      ]),
    );
  }
}

/// One of the owner's four tabs; [badge] = open alerts (red count).
class _Tab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;
  const _Tab({required this.icon, required this.label, required this.selected, required this.onTap, this.badge = 0});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final fg = selected ? p.onAccent : p.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? p.accent : p.soft,
            borderRadius: BorderRadius.circular(YmRadii.md),
            border: Border.all(color: selected ? p.accent : p.line),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              Icon(icon, size: 20, color: fg),
              if (badge > 0)
                Positioned(
                  right: -9,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: p.sos, borderRadius: BorderRadius.circular(9)),
                    child: Text('$badge',
                        style: TextStyle(color: p.onSos, fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.3)),
                  ),
                ),
            ]),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _LiveTab extends ConsumerWidget {
  final AsyncValue<List<FleetCourier>> live;
  const _LiveTab({required this.live});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final list = live.valueOrNull;
    if (list == null) {
      return live.hasError
          ? YmEmpty(l.t('flLoadErr'),
              icon: Icons.cloud_off_rounded, actionLabel: l.t('flRetry'), onAction: () => ref.invalidate(fleetLiveProvider))
          : const Center(child: YmSpinner());
    }
    if (list.isEmpty) {
      return YmEmpty(l.t('flNoCouriers'), subtitle: l.t('flNoCouriersSub'), icon: Icons.group_add_outlined);
    }
    final on = list.where((c) => c.onShift).length;
    final km = list.fold(0.0, (s, c) => s + c.kmToday);
    final alerts = [for (final c in list) if (c.alert != null) c];
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(fleetLiveProvider),
      child: ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, YmSpace.page, YmSpace.xxl), children: [
        for (final c in alerts) ...[_AlertBanner(c), const SizedBox(height: 10)],
        Row(children: [
          Expanded(child: _Kpi(value: '$on/${list.length}', label: l.t('flOnShift'), icon: Icons.circle, tint: context.ym.ok)),
          const SizedBox(width: 8),
          Expanded(child: _Kpi(value: _km(km), label: l.t('flKmToday'), icon: Icons.route_rounded)),
          const SizedBox(width: 8),
          Expanded(
            child: _Kpi(
              value: '${alerts.length}',
              label: l.t('flAlerts'),
              icon: Icons.warning_amber_rounded,
              tint: alerts.isEmpty ? null : context.ym.sos,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(YmRadii.lg),
          child: SizedBox(height: 330, child: FleetMap(couriers: list, onTap: (c) => showCourierSheet(context, c))),
        ),
        const SizedBox(height: 6),
        YmSection(
          title: l.t('flCouriers'),
          children: [for (final c in list) _CourierRow(c)],
        ),
      ]),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String value, label;
  final IconData icon;
  final Color? tint;
  const _Kpi({required this.value, required this.label, required this.icon, this.tint});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: context.ym.surface,
          borderRadius: BorderRadius.circular(YmRadii.md),
          border: Border.all(color: tint?.withValues(alpha: .5) ?? context.ym.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 12, color: tint ?? context.muted),
            const SizedBox(width: 5),
            Expanded(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(fontSize: 11.5))),
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: ymDisplay(context, 22, color: tint)),
          ),
        ]),
      );
}

/// Red banner for a courier's crash / SOS, with the fastest ways to help.
class _AlertBanner extends ConsumerWidget {
  final FleetCourier c;
  const _AlertBanner(this.c);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final a = c.alert!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.sos, borderRadius: BorderRadius.circular(YmRadii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          YmPulse(
            color: Colors.white,
            size: 40,
            child: Icon(a.crash ? Icons.car_crash_rounded : Icons.sos_rounded, color: p.onSos, size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.upper(l.t(a.crash ? 'flCrash' : 'flSos')),
                  style: TextStyle(color: p.onSos, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: .8)),
              Text(c.name, style: TextStyle(color: p.onSos, fontWeight: FontWeight.w800, fontSize: 18)),
              Text(l.ago(a.at), style: TextStyle(color: p.onSos.withValues(alpha: .85), fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: YmBtn(l.t('flGoHelp'),
                icon: Icons.navigation_rounded, kind: YmBtnKind.light, onTap: () => openNav(a.point)),
          ),
          if (c.phone != null) ...[
            const SizedBox(width: 8),
            YmBtn(l.t('flCall'), icon: Icons.call_rounded, kind: YmBtnKind.ghost, onTap: () => callPhone(c.phone)),
          ],
        ]),
        if (hasSupabase)
          TextButton(
            onPressed: () => context.push('/sos/view/${a.id}'),
            style: TextButton.styleFrom(foregroundColor: p.onSos),
            child: Text(l.t('flOpenSos')),
          ),
      ]),
    );
  }
}

class _CourierRow extends ConsumerWidget {
  final FleetCourier c;
  const _CourierRow(this.c);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final status = c.alert != null
        ? l.t(c.alert!.crash ? 'flCrash' : 'flSos')
        : c.onShift
            ? (c.speedKmh >= 3 ? l.f('flMoving', {'v': c.speedKmh.toStringAsFixed(0)}) : l.t('flStopped'))
            : (c.seenAt == null ? l.t('flOffShift') : '${l.t('flOffShift')} · ${l.ago(c.seenAt!)}');
    return YmRow(
      leading: _StatusAvatar(c),
      title: c.name,
      subtitle: status,
      trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(_km(c.kmToday), style: ymDisplay(context, 17, color: c.alert != null ? p.sos : null)),
        Text(l.t('flKmShort'), style: context.text.bodySmall?.copyWith(fontSize: 11)),
      ]),
      onTap: () => showCourierSheet(context, c),
    );
  }
}

class _StatusAvatar extends StatelessWidget {
  final FleetCourier c;
  final double radius;
  const _StatusAvatar(this.c, {this.radius = 20});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final dot = c.alert != null ? p.sos : (c.onShift ? p.ok : p.muted);
    return Stack(clipBehavior: Clip.none, children: [
      YmAvatar(c.name, radius: radius),
      Positioned(
        right: -1,
        bottom: -1,
        child: Container(
          width: 13,
          height: 13,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 2)),
        ),
      ),
    ]);
  }
}

Future<void> showCourierSheet(BuildContext context, FleetCourier c) =>
    showYmSheet(context, _CourierSheet(c));

class _CourierSheet extends ConsumerWidget {
  final FleetCourier c;
  const _CourierSheet(this.c);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final days = ref.watch(fleetReportProvider(30)).valueOrNull ?? const [];
    final mine = [for (final d in days) if (d.courierId == c.id) d];
    final today = DateTime.now();
    double since(int n) {
      final from = DateTime(today.year, today.month, today.day - n + 1);
      return mine.where((d) => !d.day.isBefore(from)).fold(0.0, (s, d) => s + d.km);
    }

    final help = c.helpPoint;
    return YmSheetBody(children: [
      Row(children: [
        _StatusAvatar(c, radius: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name, style: ymDisplay(context, 22)),
            Text(
              c.onShift
                  ? '${l.t('flOnShiftOne')} · ${c.speedKmh.toStringAsFixed(0)} ${l.t('flKmh')}'
                  : (c.seenAt == null ? l.t('flOffShift') : '${l.t('flOffShift')} · ${l.ago(c.seenAt!)}'),
              style: context.text.bodySmall,
            ),
          ]),
        ),
      ]),
      if (c.alert != null) YmNotice('${l.t(c.alert!.crash ? 'flCrash' : 'flSos')} · ${l.ago(c.alert!.at)}'),
      Row(children: [
        Expanded(child: _Kpi(value: _km(c.kmToday), label: l.t('flToday'), icon: Icons.today_rounded)),
        const SizedBox(width: 8),
        Expanded(child: _Kpi(value: _km(since(7)), label: l.t('flWeek'), icon: Icons.date_range_rounded)),
        const SizedBox(width: 8),
        Expanded(child: _Kpi(value: _km(since(30)), label: l.t('flMonth'), icon: Icons.calendar_month_rounded)),
      ]),
      _Bars(
        data: fleetPerDay(mine, DateTime(today.year, today.month, today.day - 13), today),
        height: 90,
      ),
      Row(children: [
        if (c.phone != null)
          Expanded(
              child: YmBtn(l.t('flCall'),
                  icon: Icons.call_rounded, kind: YmBtnKind.ghost, onTap: () => callPhone(c.phone))),
        if (c.phone != null && help != null) const SizedBox(width: 8),
        if (help != null)
          Expanded(
            child: YmBtn(c.alert != null ? l.t('flGoHelp') : l.t('flRoute'),
                icon: Icons.navigation_rounded,
                kind: c.alert != null ? YmBtnKind.sos : YmBtnKind.accent,
                onTap: () => openNav(help)),
          ),
      ]),
    ]);
  }
}

// ───────────────────────────── Map ─────────────────────────────

/// Own couriers only: live pins, a red pin for a crash / SOS. Google Maps
/// where it runs, a schematic radar elsewhere (keyless preview, tests).
class FleetMap extends StatelessWidget {
  final List<FleetCourier> couriers;
  final ValueChanged<FleetCourier> onTap;
  const FleetMap({super.key, required this.couriers, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shown = [for (final c in couriers) if (c.alert != null || c.point != null) c];
    if (!googleMapsReady) return _Radar(couriers: shown, onTap: onTap);
    final pts = [for (final c in shown) c.alert?.point ?? c.point!];
    final center = pts.isEmpty
        ? bakuCenter
        : LatLng(pts.map((e) => e.latitude).reduce((a, b) => a + b) / pts.length,
            pts.map((e) => e.longitude).reduce((a, b) => a + b) / pts.length);
    return YmMap(
      center: center,
      zoom: 12.5,
      markers: [
        for (final c in shown)
          YmMarker(
            id: 'c:${c.id}',
            point: c.alert?.point ?? c.point!,
            look: c.alert != null ? 'sos:false' : 'fc:${YmAvatar.initials(c.name)}',
            pin: c.alert != null ? const SosPin() : _CourierPin(name: c.name),
            size: c.alert != null ? const Size(68, 68) : const Size(40, 40),
            z: c.alert != null ? 3 : 1,
            onTap: () => onTap(c),
          ),
      ],
    );
  }
}

class _CourierPin extends StatelessWidget {
  final String name;
  const _CourierPin({required this.name});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    const s = 36.0;
    return Container(
      width: s,
      height: s,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.accent,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF060C20), width: 2.5),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Text(YmAvatar.initials(name),
          style: TextStyle(color: p.onAccent, fontWeight: FontWeight.w900, fontSize: s * .34, height: 1)),
    );
  }
}

class _Radar extends StatefulWidget {
  final List<FleetCourier> couriers;
  final ValueChanged<FleetCourier> onTap;
  const _Radar({required this.couriers, required this.onTap});
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController sweep =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      sweep.stop();
    } else if (!sweep.isAnimating) {
      sweep.repeat();
    }
  }

  @override
  void dispose() {
    sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.couriers;
    final pts = [for (final c in cs) c.alert?.point ?? c.point!];
    var minLat = 40.37, maxLat = 40.44, minLng = 49.82, maxLng = 49.92;
    if (pts.isNotEmpty) {
      minLat = pts.map((e) => e.latitude).reduce(min);
      maxLat = pts.map((e) => e.latitude).reduce(max);
      minLng = pts.map((e) => e.longitude).reduce(min);
      maxLng = pts.map((e) => e.longitude).reduce(max);
    }
    final padLat = max(.004, (maxLat - minLat) * .18), padLng = max(.005, (maxLng - minLng) * .18);
    minLat -= padLat;
    maxLat += padLat;
    minLng -= padLng;
    maxLng += padLng;
    return LayoutBuilder(builder: (context, box) {
      Offset at(LatLng p) => Offset(
            (p.longitude - minLng) / (maxLng - minLng) * box.maxWidth,
            (1 - (p.latitude - minLat) / (maxLat - minLat)) * box.maxHeight,
          );
      return Stack(children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: sweep,
            builder: (_, __) => CustomPaint(painter: _RadarPainter(sweep.value, context.ym.accent)),
          ),
        ),
        for (final c in cs)
          Positioned(
            left: at(c.alert?.point ?? c.point!).dx - (c.alert != null ? 34 : 18),
            top: at(c.alert?.point ?? c.point!).dy - (c.alert != null ? 34 : 18),
            child: GestureDetector(
              onTap: () => widget.onTap(c),
              child: Semantics(
                button: true,
                label: c.name,
                child: c.alert != null
                    ? YmPulse(color: context.ym.sos, size: 68, child: const SosPin())
                    : _CourierPin(name: c.name),
              ),
            ),
          ),
        Positioned(
          left: 12,
          bottom: 10,
          child: Text('BAKI',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: .35), fontWeight: FontWeight.w900, letterSpacing: 3, fontSize: 12)),
        ),
      ]);
    });
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  final Color accent;
  _RadarPainter(this.t, this.accent);
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(
        r,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xFF14285E), Color(0xFF03060F)], radius: 1.1)
              .createShader(r));
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .06)
      ..strokeWidth = 1;
    for (var x = 0.0; x < s.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), grid);
    }
    for (var y = 0.0; y < s.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), grid);
    }
    // A few "avenues" so it reads as a city, not a chart.
    final road = Paint()
      ..color = Colors.white.withValues(alpha: .10)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(0, s.height * .78)
          ..quadraticBezierTo(s.width * .45, s.height * .62, s.width, s.height * .86),
        road);
    canvas.drawLine(Offset(s.width * .3, 0), Offset(s.width * .42, s.height), road);
    canvas.drawLine(Offset(s.width * .72, 0), Offset(s.width * .6, s.height), road);
    canvas.drawLine(Offset(0, s.height * .3), Offset(s.width, s.height * .22), road);
    final c = s.center(Offset.zero);
    final ring = Paint()
      ..color = accent.withValues(alpha: .14)
      ..style = PaintingStyle.stroke;
    final R = s.longestSide * .62;
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(c, R * i / 3, ring);
    }
    final a = t * 2 * pi;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: R),
      a - .6,
      .6,
      true,
      Paint()
        ..shader = SweepGradient(
          startAngle: a - .6,
          endAngle: a,
          colors: [accent.withValues(alpha: 0), accent.withValues(alpha: .16)],
        ).createShader(Rect.fromCircle(center: c, radius: R)),
    );
  }

  @override
  bool shouldRepaint(_RadarPainter o) => o.t != t;
}

// ───────────────────────────── Reports ─────────────────────────────

class _ReportTab extends ConsumerStatefulWidget {
  const _ReportTab();
  @override
  ConsumerState<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends ConsumerState<_ReportTab> {
  int days = 7;

  void _share(L10n l, List<FleetTotals> rows, double km) {
    final period = l.t(_periods.firstWhere((p) => p.$1 == days).$2);
    final b = StringBuffer('${l.t('flReport')} · $period\n${l.t('flTotal')}: ${_km(km)} ${l.t('flKmShort')}\n\n');
    for (final (i, r) in rows.indexed) {
      b.writeln('${i + 1}. ${r.name} — ${_km(r.km)} ${l.t('flKmShort')} · ${_hours(l, r.rideSec)}'
          ' · ${l.t('flMax')} ${r.maxKmh.toStringAsFixed(0)} ${l.t('flKmh')}');
    }
    Share.share(b.toString());
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final rep = ref.watch(fleetReportProvider(days));
    final today = DateTime.now();
    return ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, YmSpace.page, YmSpace.xxl), children: [
      YmSegmented<int>(
        options: [for (final p in _periods) (p.$1, l.t(p.$2))],
        value: days,
        onChanged: (v) => setState(() => days = v),
      ),
      const SizedBox(height: 12),
      ...rep.when(
        loading: () => [const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()))],
        error: (_, __) => [YmEmpty(l.t('flLoadErr'), icon: Icons.cloud_off_rounded)],
        data: (all) {
          final rows = fleetTotals(all);
          final km = rows.fold(0.0, (s, r) => s + r.km);
          final sec = rows.fold(0, (s, r) => s + r.rideSec);
          final active = rows.where((r) => r.km > 0).length;
          final top = rows.isEmpty ? 1.0 : max(rows.first.km, 1.0);
          return [
            Row(children: [
              Expanded(child: _Kpi(value: _km(km), label: l.t('flTotalKm'), icon: Icons.route_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _Kpi(value: _hours(l, sec), label: l.t('flRideTime'), icon: Icons.timer_outlined)),
              const SizedBox(width: 8),
              Expanded(
                child: _Kpi(
                    value: active == 0 ? '0' : _km(km / active), label: l.t('flPerCourier'), icon: Icons.person_outline),
              ),
            ]),
            const SizedBox(height: 12),
            if (days > 1)
              YmCard(children: [
                YmLbl(l.t('flByDay')),
                _Bars(data: fleetPerDay(all, DateTime(today.year, today.month, today.day - days + 1), today), height: 120),
              ]),
            YmSection(
              title: l.t('flByCourier'),
              trailing: rows.isEmpty
                  ? null
                  : TextButton.icon(
                      onPressed: () => _share(l, rows, km),
                      icon: const Icon(Icons.ios_share_rounded, size: 16),
                      label: Text(l.t('flShare')),
                    ),
              children: [
                if (rows.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l.t('flNoData'))),
                for (final (i, r) in rows.indexed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        SizedBox(
                            width: 26,
                            child: Text('${i + 1}', style: ymDisplay(context, 15, color: context.muted))),
                        Expanded(
                            child: Text(r.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                        Text('${_km(r.km)} ${l.t('flKmShort')}', style: ymDisplay(context, 16)),
                      ]),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 26),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: r.km / top,
                            minHeight: 6,
                            backgroundColor: context.ym.soft,
                            color: i == 0 ? context.ym.accent : context.ym.blue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 26),
                        child: Text(
                          [
                            _hours(l, r.rideSec),
                            if (days > 1) l.f('flDaysActive', {'n': '${r.activeDays}'}),
                            '${l.t('flAvg')} ${r.avgKmh.toStringAsFixed(0)} ${l.t('flKmh')}',
                            '${l.t('flMax')} ${r.maxKmh.toStringAsFixed(0)}',
                          ].join(' · '),
                          style: context.text.bodySmall,
                        ),
                      ),
                    ]),
                  ),
              ],
            ),
          ];
        },
      ),
    ]);
  }
}

/// Simple day bars; today's bar in the accent colour.
class _Bars extends StatelessWidget {
  final List<(DateTime, double)> data;
  final double height;
  const _Bars({required this.data, this.height = 110});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final top = data.isEmpty ? 1.0 : max(1.0, data.map((e) => e.$2).reduce(max));
    final n = data.length;
    final every = n <= 7 ? 1 : (n <= 14 ? 2 : 5);
    return SizedBox(
      height: height + 18,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, d) in data.indexed)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: n > 20 ? 1 : 3),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Tooltip(
                  message: '${d.$1.day}.${d.$1.month.toString().padLeft(2, '0')} · ${_km(d.$2)} km',
                  child: Container(
                    height: max(3, d.$2 / top * height),
                    decoration: BoxDecoration(
                      color: i == n - 1 ? p.accent : p.blue.withValues(alpha: .75),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 14,
                  child: (n - 1 - i) % every == 0
                      ? FittedBox(child: Text('${d.$1.day}', style: context.text.bodySmall?.copyWith(fontSize: 10)))
                      : null,
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────────── Leaderboard ─────────────────────────────

/// Fleet leaderboard, seen by the owner and every courier of the fleet.
class FleetBoard extends ConsumerStatefulWidget {
  const FleetBoard({super.key});
  @override
  ConsumerState<FleetBoard> createState() => _FleetBoardState();
}

class _FleetBoardState extends ConsumerState<FleetBoard> {
  int days = 7;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final board = ref.watch(fleetBoardProvider(days));
    final me = fleetMeId;
    String name(FleetBoardRow r) => r.id == me ? l.t('flYou') : r.name;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.emoji_events_rounded, color: context.ym.accent),
        const SizedBox(width: 6),
        Expanded(child: Text(context.upper(l.t('flBoard')), style: ymDisplay(context, 20))),
      ]),
      const SizedBox(height: 10),
      YmSegmented<int>(
        options: [for (final p in _periods) (p.$1, l.t(p.$2))],
        value: days,
        onChanged: (v) => setState(() => days = v),
      ),
      const SizedBox(height: 12),
      board.when(
        loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner())),
        error: (_, __) => YmEmpty(l.t('flLoadErr'), icon: Icons.cloud_off_rounded),
        data: (rows) {
          if (rows.isEmpty) return YmEmpty(l.t('flNoData'), icon: Icons.emoji_events_outlined);
          final mine = rows.indexWhere((r) => r.id == me);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Podium(rows: rows.take(3).toList(), name: name, me: me),
            if (mine > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: YmNotice(
                  l.f('flGap', {
                    'km': _km(rows[mine - 1].km - rows[mine].km),
                    'n': '${rows[mine - 1].rank}',
                  }),
                  tone: YmTone.info,
                  icon: Icons.trending_up_rounded,
                ),
              ),
            if (mine == 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: YmNotice(l.t('flYouLead'), tone: YmTone.success, icon: Icons.workspace_premium_rounded),
              ),
            if (rows.length > 3)
              YmSection(children: [
                for (final r in rows.skip(3))
                  Container(
                    color: r.id == me ? context.ym.accent.withValues(alpha: .14) : null,
                    padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                    child: Row(children: [
                      SizedBox(width: 30, child: Text('${r.rank}', style: ymDisplay(context, 16, color: context.muted))),
                      YmAvatar(r.name, radius: 16),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(name(r),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: r.id == me ? FontWeight.w800 : FontWeight.w600))),
                      Text('${_km(r.km)} ${l.t('flKmShort')}', style: ymDisplay(context, 15)),
                    ]),
                  ),
              ]),
          ]);
        },
      ),
    ]);
  }
}

class _Podium extends ConsumerWidget {
  final List<FleetBoardRow> rows;
  final String Function(FleetBoardRow) name;
  final String? me;
  const _Podium({required this.rows, required this.name, required this.me});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    // Order on the podium: 2nd, 1st, 3rd.
    final order = [if (rows.length > 1) 1, 0, if (rows.length > 2) 2];
    const heights = [96.0, 70.0, 54.0];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(YmRadii.xl),
        gradient: const LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF172E6B), Color(0xFF03060F)]),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final i in order)
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (i == 0) const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFCB03), size: 26),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(shape: BoxShape.circle, color: _medal(rows[i].rank)),
                child: YmAvatar(rows[i].name, radius: i == 0 ? 28 : 22),
              ),
              const SizedBox(height: 6),
              Text(name(rows[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: rows[i].id == me ? FontWeight.w900 : FontWeight.w700,
                      fontSize: 13)),
              Text('${_km(rows[i].km)} ${l.t('flKmShort')}',
                  style: const TextStyle(color: YmColors.welcomeMuted, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Container(
                height: heights[i],
                margin: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: _medal(rows[i].rank).withValues(alpha: i == 0 ? 1 : .85),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                ),
                alignment: Alignment.center,
                child: Text('${rows[i].rank}',
                    style: ymDisplay(context, 30, color: const Color(0xFF060C20), w: FontWeight.w900)),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ───────────────────────────── Team ─────────────────────────────

class _TeamTab extends ConsumerStatefulWidget {
  final FleetInfo info;
  final List<FleetCourier> live;
  const _TeamTab({required this.info, required this.live});
  @override
  ConsumerState<_TeamTab> createState() => _TeamTabState();
}

class _TeamTabState extends ConsumerState<_TeamTab> {
  late String? code = widget.info.code;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    return ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, YmSpace.page, YmSpace.xxl), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(YmRadii.xl)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.upper(l.t('flInvite')),
              style: TextStyle(color: p.onAccent, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 1)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SelectableText(code ?? '—',
                style: ymDisplay(context, 40, color: p.onAccent, w: FontWeight.w900).copyWith(letterSpacing: 4)),
          ),
          const SizedBox(height: 4),
          Text(l.t('flInviteSub'), style: TextStyle(color: p.onAccent.withValues(alpha: .8), fontSize: 13, height: 1.35)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            YmBtn(l.t('flCopy'), small: true, icon: Icons.copy_rounded, onTap: () {
              Clipboard.setData(ClipboardData(text: code ?? ''));
              ymToast(context, l.t('flCopied'));
            }),
            YmBtn(l.t('flShare'),
                small: true,
                icon: Icons.ios_share_rounded,
                onTap: () => Share.share(l.f('flInviteMsg', {'name': widget.info.name ?? '', 'code': code ?? ''}))),
            YmBtn(l.t('flNewCode'), small: true, kind: YmBtnKind.ghost, fixedInk: true, icon: Icons.refresh_rounded,
                onTap: () async {
              final ok = await ymConfirm(context,
                  title: l.t('flNewCodeQ'), body: l.t('flNewCodeBody'), confirm: l.t('flNewCode'), cancel: l.t('cancel'));
              if (!ok) return;
              final c = await FleetRepo.regenCode();
              if (c != null && mounted) setState(() => code = c);
            }),
          ]),
        ]),
      ),
      YmSection(
        title: l.f('flMembers', {'n': '${widget.live.length}'}),
        children: [
          if (widget.live.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l.t('flNoCouriersSub'))),
          for (final c in widget.live)
            YmRow(
              leading: _StatusAvatar(c),
              title: c.name,
              subtitle: c.phone,
              trailing: IconButton(
                tooltip: l.t('flRemove'),
                icon: Icon(Icons.person_remove_outlined, color: p.sos),
                onPressed: () async {
                  final ok = await ymConfirm(context,
                      title: l.f('flRemoveQ', {'name': c.name}),
                      body: l.t('flRemoveBody'),
                      confirm: l.t('flRemove'),
                      cancel: l.t('cancel'),
                      destructive: true);
                  if (!ok) return;
                  await FleetRepo.kick(c.id);
                  ref.invalidate(fleetLiveProvider);
                  ref.invalidate(fleetProvider);
                },
              ),
            ),
        ],
      ),
      YmSection(title: l.t('flSettings'), children: [
        YmRow(
          icon: Icons.edit_outlined,
          title: l.t('flRename'),
          value: widget.info.name,
          onTap: () async {
            final n = await ymPrompt(context, title: l.t('flRename'), confirm: l.t('save'), cancel: l.t('cancel'));
            if (n == null || n.length < 2) return;
            await FleetRepo.rename(n);
            ref.invalidate(fleetProvider);
          },
        ),
        YmRow(
          icon: Icons.delete_outline_rounded,
          title: l.t('flDelete'),
          destructive: true,
          onTap: () async {
            final ok = await ymConfirm(context,
                title: l.t('flDeleteQ'),
                body: l.t('flDeleteBody'),
                confirm: l.t('flDelete'),
                cancel: l.t('cancel'),
                destructive: true);
            if (!ok) return;
            await FleetRepo.deleteFleet();
            ref.invalidate(fleetProvider);
          },
        ),
      ]),
      const SizedBox(height: 12),
      YmNote(l.t('flB2bNote')),
    ]);
  }
}

// ───────────────────────────── Courier ─────────────────────────────

class _CourierView extends ConsumerWidget {
  final FleetInfo info;
  const _CourierView({required this.info});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final days = ref.watch(fleetMyDaysProvider).valueOrNull ?? const <FleetDay>[];
    final week = ref.watch(fleetBoardProvider(7)).valueOrNull ?? const <FleetBoardRow>[];
    final today = DateTime.now();
    double since(int n) {
      final from = DateTime(today.year, today.month, today.day - n + 1);
      return days.where((d) => !d.day.isBefore(from)).fold(0.0, (s, d) => s + d.km);
    }

    final streak = fleetStreak(days, today);
    final best = days.isEmpty ? 0.0 : days.map((d) => d.km).reduce(max);
    final myRank = week.where((r) => r.id == fleetMeId).firstOrNull?.rank;
    final badges = [
      (Icons.local_fire_department_rounded, l.f('flBStreak', {'n': '7'}), streak >= 7),
      (Icons.bolt_rounded, l.t('flB100'), best >= 100),
      (Icons.military_tech_rounded, l.t('flB1000'), since(30) >= 1000),
      (Icons.emoji_events_rounded, l.t('flBTop3'), myRank != null && myRank <= 3),
      (Icons.calendar_month_rounded, l.f('flBDays', {'n': '20'}), days.where((d) => d.km >= 1).length >= 20),
    ];
    return YmScaffold(
      title: info.name ?? l.t('flTitle'),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(fleetMyDaysProvider);
          ref.invalidate(fleetBoardProvider);
        },
        child: ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, YmSpace.page, YmSpace.xxl), children: [
          if (FleetRepo.demo) ...[_DemoSwitch(info.role), const SizedBox(height: 12)],
          _ShiftCard(info: info, todayKm: since(1)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Kpi(value: _km(since(1)), label: l.t('flToday'), icon: Icons.today_rounded)),
            const SizedBox(width: 8),
            Expanded(child: _Kpi(value: _km(since(7)), label: l.t('flWeek'), icon: Icons.date_range_rounded)),
            const SizedBox(width: 8),
            Expanded(child: _Kpi(value: _km(since(30)), label: l.t('flMonth'), icon: Icons.calendar_month_rounded)),
          ]),
          const SizedBox(height: 12),
          YmCard(children: [
            Row(children: [
              Expanded(child: YmLbl(l.t('flLast14'))),
              Icon(Icons.local_fire_department_rounded, size: 16, color: streak > 0 ? context.ym.accent : context.muted),
              const SizedBox(width: 4),
              Text(l.f('flStreak', {'n': '$streak'}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
            _Bars(data: fleetPerDay(days, DateTime(today.year, today.month, today.day - 13), today), height: 100),
          ]),
          const SizedBox(height: 12),
          YmLbl(l.t('flBadges')),
          const SizedBox(height: 8),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: badges.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => _Badge(icon: badges[i].$1, label: badges[i].$2, on: badges[i].$3),
            ),
          ),
          const SizedBox(height: 18),
          const FleetBoard(),
          const SizedBox(height: 16),
          YmNote(l.f('flCourierNote', {'owner': info.ownerName ?? '—'})),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () async {
              final ok = await ymConfirm(context,
                  title: l.t('flLeaveQ'),
                  body: l.t('flLeaveBody'),
                  confirm: l.t('flLeave'),
                  cancel: l.t('cancel'),
                  destructive: true);
              if (!ok) return;
              await ref.read(fleetShiftProvider.notifier).stop();
              await FleetRepo.leave();
              ref.invalidate(fleetProvider);
            },
            style: TextButton.styleFrom(foregroundColor: context.ym.sos),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(l.t('flLeave')),
          ),
        ]),
      ),
    );
  }
}

class _ShiftCard extends ConsumerWidget {
  final FleetInfo info;
  final double todayKm;
  const _ShiftCard({required this.info, required this.todayKm});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final on = ref.watch(fleetShiftProvider);
    final live = ref.watch(fleetShiftKmProvider);
    final p = context.ym;
    final fg = on ? const Color(0xFF060C20) : Colors.white;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(YmRadii.xl),
        color: on ? p.accent : null,
        gradient: on
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF172E6B), Color(0xFF03060F)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: fg, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(context.upper(l.t(on ? 'flShiftOn' : 'flShiftOff')),
                style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1)),
          ),
          Text(l.f('flMembersShort', {'n': '${info.members}'}),
              style: TextStyle(color: fg.withValues(alpha: .75), fontSize: 12)),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_km(todayKm + live), style: ymDisplay(context, 48, color: fg, w: FontWeight.w900)),
          const SizedBox(width: 6),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Text(l.t('flKmTodayShort'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg.withValues(alpha: .8), fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
        Text(on ? l.t('flShiftOnSub') : l.t('flShiftOffSub'),
            style: TextStyle(color: fg.withValues(alpha: .8), fontSize: 13, height: 1.35)),
        const SizedBox(height: 14),
        YmBtn(
          on ? l.t('flEndShift') : l.t('flStartShift'),
          block: true,
          kind: on ? YmBtnKind.ink : YmBtnKind.accent,
          fixedInk: on,
          icon: on ? Icons.stop_rounded : Icons.play_arrow_rounded,
          onTap: () async {
            final n = ref.read(fleetShiftProvider.notifier);
            on ? await n.stop() : await n.start();
            ref.invalidate(fleetBoardProvider);
            ref.invalidate(fleetMyDaysProvider);
          },
        ),
      ]),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  const _Badge({required this.icon, required this.label, required this.on});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Opacity(
      opacity: on ? 1 : .45,
      child: Container(
        width: 96,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(YmRadii.lg),
          border: Border.all(color: on ? p.accent : p.line, width: on ? 1.5 : 1),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: on ? p.accent : p.soft, shape: BoxShape.circle),
            child: Icon(on ? icon : Icons.lock_outline_rounded, color: on ? p.onAccent : p.muted, size: 21),
          ),
          const SizedBox(height: 6),
          Text(label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2)),
        ]),
      ),
    );
  }
}
