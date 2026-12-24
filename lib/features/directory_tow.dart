import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/art.dart';
import '../core/backend.dart';
import '../core/engine.dart';
import '../core/geo.dart';
import '../core/l10n.dart';
import 'package:latlong2/latlong.dart';
import '../core/models.dart';
import '../core/photos.dart';
import '../core/pickers.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'profile.dart' show PersonRow;
import 'billing.dart' show PageTopCard, SubscriptionTile;
import 'moto_picker.dart' show pickMotoBrand;
import 'parts.dart' show MechanicParts;

/// What a mechanic can fix (mechanic_profiles.skills).
const mechSkills = [
  'engine', 'fuel', 'electrics', 'chain', 'brakes', 'tires',
  'suspension', 'battery', 'diagnostics', 'service', 'tuning', 'body',
];

IconData skillIcon(String s) => switch (s) {
      'engine' => Icons.settings_rounded,
      'fuel' => Icons.local_gas_station_rounded,
      'electrics' => Icons.electrical_services_rounded,
      'chain' => Icons.link_rounded,
      'brakes' => Icons.do_not_step_rounded,
      'tires' => Icons.trip_origin_rounded,
      'suspension' => Icons.height_rounded,
      'battery' => Icons.battery_charging_full_rounded,
      'diagnostics' => Icons.monitor_heart_rounded,
      'service' => Icons.oil_barrel_rounded,
      'tuning' => Icons.speed_rounded,
      _ => Icons.format_paint_rounded,
    };

/// Grid of small square tiles (4 per row).
Widget skillGrid(L10n l, {required bool Function(String) selected, required ValueChanged<String> onTap, Map<String, int>? counts}) =>
    GridView.count(
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: counts == null ? 1.05 : .95,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        for (final k in mechSkills)
          YmBigTile(
            square: true,
            icon: skillIcon(k),
            label: l.t('sk_$k'),
            sub: counts == null ? null : '${counts[k] ?? 0}',
            selected: selected(k),
            onTap: () => onTap(k),
          ),
      ],
    );

/// Engine filter on the Masters tab (set from SOS sheets): petrol | electric.
final servicesFilterProvider = StateProvider<String?>((_) => null);

/// Whole number typed in a form field, if it is within [min]..[max].
int? _int(TextEditingController c, int min, int max) {
  final v = int.tryParse(c.text.trim());
  return v == null || v < min || v > max ? null : v;
}

String fmtNum(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

Future<void> _copyPhone(BuildContext context, L10n l, String? phone) async {
  if (phone == null) return;
  await Clipboard.setData(ClipboardData(text: phone));
  if (context.mounted) ymToast(context, '${l.t('copied')}: ${fmtPhone(phone)}');
}

/// Mechanics who come to the rider (mobile / both), online, within [km].
List<MechanicInfo> mechanicsOnCall(List<MechanicInfo> all, {String? engine, double km = 15}) => [
      for (final m in all)
        if (m.online && m.kind != 'garage' && m.distKm <= km && servesEngine(m.services, engine)) m
    ]..sort((a, b) => a.distKm.compareTo(b.distKm));

/// Workshops the rider can ride to, nearest first.
List<MechanicInfo> workshopsNear(List<MechanicInfo> all, {String? engine}) => [
      for (final m in all)
        if (m.kind != 'mobile' && m.point != null && servesEngine(m.services, engine)) m
    ]..sort((a, b) => a.distKm.compareTo(b.distKm));

/// Opens the call flow, or the live call when there already is one.
void startMechanicCall(BuildContext context, WidgetRef ref) {
  HapticFeedback.mediumImpact();
  context.push(ref.read(myOrderProvider) != null ? '/call/track' : '/call/new');
}

// ═════════════════════════ Masters tab ═════════════════════════

/// Workshops first ("ride over"), and right on top the alternative:
/// don't want to ride to a workshop? Call a mechanic to you.
class MastersScreen extends ConsumerStatefulWidget {
  const MastersScreen({super.key});
  @override
  ConsumerState<MastersScreen> createState() => _MastersScreenState();
}

class _MastersScreenState extends ConsumerState<MastersScreen> {
  String q = '';

  /// garage | mobile | null (both).
  String? kind;

  /// near | rating | cheap
  String sort = 'near';

  /// What needs fixing (one of mechSkills).
  String? skill;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final filter = ref.watch(servicesFilterProvider);
    final async = ref.watch(mechanicsProvider);
    final role = ref.watch(sessionProvider.select((s) => s.role));
    final all = async.valueOrNull ?? const <MechanicInfo>[];
    final needle = q.toLowerCase();
    bool kindOk(MechanicInfo m) => kind == null || m.kind == 'both' || m.kind == kind;
    final shown = [
      for (final m in all)
        if (servesEngine(m.services, filter) && kindOk(m) && (skill == null || m.skills.contains(skill)) &&
            (needle.isEmpty || '${m.name} ${m.area ?? ''} ${m.note ?? ''} ${m.brands.join(' ')} ${[for (final k in m.skills) l.t('sk_$k')].join(' ')}'.toLowerCase().contains(needle)))
          m
    ]..sort((a, b) => a.top != b.top
        ? (a.top ? -1 : 1)
        : switch (sort) {
            'rating' => b.rating.compareTo(a.rating),
            'cheap' => (a.priceFrom ?? 1 << 30).compareTo(b.priceFrom ?? 1 << 30),
            _ => a.distKm.compareTo(b.distKm),
          });
    final skillCount = <String, int>{};
    for (final m in all) {
      if (servesEngine(m.services, filter) && kindOk(m)) {
        for (final k in m.skills) {
          skillCount[k] = (skillCount[k] ?? 0) + 1;
        }
      }
    }
    int engineCount(String e) => all.where((m) => servesEngine(m.services, e) && kindOk(m)).length;
    int kindCount(String k) => all.where((m) => servesEngine(m.services, filter) && (m.kind == 'both' || m.kind == k)).length;
    final onCall = mechanicsOnCall(all, engine: filter).length;
    var i = 0;

    return YmPage(
      title: l.t('mastersTitle'),
      onRefresh: () async => ref.invalidate(mechanicsProvider),
      header: Padding(
        padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
        child: TextField(
          onChanged: (v) => setState(() => q = v.trim()),
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(hintText: l.t('searchMaster'), prefixIcon: const Icon(Icons.search_rounded)),
        ),
      ),
      children: [
        if (role == UserRole.mechanic)
          YmCta(text: l.t('workCtaText'), button: l.t('workCtaBtn'), onTap: () => context.push('/work'))
        else
          _CallStrip(onCall: onCall),
        Row(children: [
          for (final (n, e) in engines.indexed) ...[
            if (n > 0) const SizedBox(width: 8),
            Expanded(
              child: YmBigTile(
                icon: e == 'electric' ? Icons.bolt_rounded : Icons.local_gas_station_rounded,
                label: l.t(e == 'electric' ? 'tileElectric' : 'tilePetrol'),
                sub: '${engineCount(e)}',
                selected: filter == e,
                onTap: () => ref.read(servicesFilterProvider.notifier).state = filter == e ? null : e,
              ),
            ),
          ],
        ]),
        Row(children: [
          for (final (n, k) in ['garage', 'mobile'].indexed) ...[
            if (n > 0) const SizedBox(width: 8),
            Expanded(
              child: YmBigTile(
                icon: k == 'garage' ? Icons.storefront_rounded : Icons.airport_shuttle_rounded,
                label: l.t(k == 'garage' ? 'tileWorkshop' : 'tileComes'),
                sub: '${kindCount(k)}',
                selected: kind == k,
                onTap: () => setState(() => kind = kind == k ? null : k),
              ),
            ),
          ],
        ]),
        YmLbl(l.t('whatNeeded')),
        skillGrid(l, counts: skillCount, selected: (k) => skill == k, onTap: (k) => setState(() => skill = skill == k ? null : k)),
        _ResultsBar(
          label: l.n('mastersN', shown.length),
          sort: sort,
          options: [('near', l.t('sortNear')), ('rating', l.t('sortRating')), ('cheap', l.t('sortCheap'))],
          onSort: (v) => setState(() => sort = v),
        ),
        if (async.isLoading && !async.hasValue)
          for (var k = 0; k < 3; k++) const YmSkeleton(height: 150)
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(mechanicsProvider))
        else if (shown.isEmpty)
          YmEmptyBox(l.t('noMasterSvc'))
        else
          for (final m in shown) YmAppear(index: i++, child: MasterCard(m: m)),
        if (role == UserRole.rider)
          _JoinStrip(icon: Icons.handyman_rounded, text: l.t('joinCta'), button: l.t('joinAsMaster'), onTap: () => showMasterForm(context)),
      ],
    );
  }
}

/// "N mechanics" + sort menu above a list.
class _ResultsBar extends StatelessWidget {
  final String label, sort;
  final List<(String, String)> options;
  final ValueChanged<String> onSort;
  const _ResultsBar({required this.label, required this.sort, required this.options, required this.onSort});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Row(children: [
      Expanded(child: YmLbl(label)),
      DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: sort,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: p.surface,
          style: TextStyle(fontSize: 14, color: p.ink, fontFamily: YmFonts.body),
          items: [for (final (v, t) in options) DropdownMenuItem(value: v, child: Text(t))],
          onChanged: (v) => onSort(v ?? options.first.$1),
        ),
      ),
    ]);
  }
}

/// Dashed "open your own page" row at the bottom of a directory.
class _JoinStrip extends StatelessWidget {
  final IconData icon;
  final String text, button;
  final VoidCallback onTap;
  const _JoinStrip({required this.icon, required this.text, required this.button, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line, width: 1.5)),
        child: Row(children: [
          Icon(icon, color: p.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, color: p.ink, height: 1.3))),
          const SizedBox(width: 8),
          Text(button, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.ink)),
        ]),
      ),
    );
  }
}

/// Compact dark strip: call a mechanic to you.
class _CallStrip extends ConsumerWidget {
  final int onCall;
  const _CallStrip({required this.onCall});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final order = ref.watch(myOrderProvider);
    return Material(
      color: const Color(0xFF151A26),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => startMechanicCall(context, ref),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.t('callStripTitle'), style: const TextStyle(color: YmColors.welcomeText, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Row(children: [
                  YmDot(onCall > 0 ? context.ym.ok : YmColors.welcomeMuted, size: 7),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      order != null
                          ? l.f('callHeroLive', {'status': l.t('st_${order.status.name}')})
                          : onCall > 0
                              ? l.n('onCallNear', onCall)
                              : l.t('callStripNobody'),
                      maxLines: 2,
                      style: const TextStyle(fontSize: 12.5, color: YmColors.welcomeMuted),
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(width: 10),
            YmBtn(order != null ? l.t('callHeroOpen') : l.t('callStripBtn'), small: true, kind: YmBtnKind.accent,
                onTap: () => startMechanicCall(context, ref)),
          ]),
        ),
      ),
    );
  }
}

/// "Don't want to ride to a workshop? Call a mechanic" — dark hero card.
class CallHeroCard extends ConsumerWidget {
  /// Mobile mechanics online nearby right now.
  final int onCall;
  const CallHeroCard({super.key, required this.onCall});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final order = ref.watch(myOrderProvider);
    const fg = YmColors.welcomeText;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => startMechanicCall(context, ref),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF23282F), YmColors.welcomeBg],
            ),
            border: context.isDark ? Border.all(color: p.line) : null,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: context.isDark ? .4 : .18), blurRadius: 22, offset: const Offset(0, 10))],
          ),
          child: Stack(children: [
            const Positioned(
              right: -18,
              bottom: -22,
              child: Opacity(opacity: .07, child: YmGlyph('wrench', size: 150, color: fg)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.up(l.t('callHeroKicker')),
                    style: const TextStyle(color: YmColors.amberBright, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                const SizedBox(height: 8),
                Text(l.t('callHeroTitle'),
                    style: const TextStyle(fontFamily: YmFonts.display, fontSize: 25, fontWeight: FontWeight.w700, height: 1.08, color: fg, letterSpacing: .3)),
                const SizedBox(height: 10),
                Row(children: [
                  YmDot(onCall > 0 ? p.ok : YmColors.welcomeMuted, size: 8),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      order != null
                          ? l.f('callHeroLive', {'status': l.t('st_${order.status.name}')})
                          : onCall > 0
                              ? l.n('onCallNear', onCall)
                              : l.t('callHeroNobody'),
                      style: const TextStyle(fontSize: 13, color: YmColors.welcomeMuted, height: 1.3),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                YmBtn(order != null ? l.t('callHeroOpen') : l.t('callHeroBtn'),
                    kind: YmBtnKind.accent, icon: Icons.arrow_forward_rounded, onTap: () => startMechanicCall(context, ref)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// How a mechanic works + which engines, as tags.
List<Widget> mechanicTags(L10n l, MechanicInfo m) => [
      YmTag(l.t('kindTag_${m.kind}')),
      for (final e in servedEngines(m.services)) YmTag(l.t('eng_$e')),
    ];

/// Directory card: name, rating · distance · area, open pill, tags, big buttons.
class MasterCard extends ConsumerWidget {
  final MechanicInfo m;
  const MasterCard({super.key, required this.m});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final mine = m.ownerId != null && m.ownerId == myUid;
    final live = m.kind != 'garage' && m.online;
    return YmCard(
      borderColor: m.top ? p.accent : null,
      borderWidth: m.top ? 2 : 1,
      onTap: () => showMasterSheet(context, m),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Avatar(url: m.photoUrl, icon: Icons.build_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                if (m.top) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill('TOP', kind: YmPillKind.vip)),
                if (m.top) const WidgetSpan(child: SizedBox(width: 6)),
                TextSpan(text: m.name),
                if (mine) const WidgetSpan(child: SizedBox(width: 6)),
                if (mine) WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('yours'))),
              ]), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text.rich(TextSpan(children: [
                const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.star_rounded, size: 15, color: Color(0xFFE0A800))),
                TextSpan(text: ' ${m.rating.toStringAsFixed(1)}'),
                if (m.ordersDone > 0) TextSpan(text: ' (${m.ordersDone})'),
                if (m.point != null) TextSpan(text: ' · ${fmtKm(m.distKm)}'),
                if (m.area?.isNotEmpty == true) TextSpan(text: ' · ${m.area}'),
              ]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
            ]),
          ),
          if (live) ...[const SizedBox(width: 6), YmStatusPill(l.t('onCallNow'), kind: YmPillKind.free)],
        ]),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (m.priceFrom != null) YmTag(l.t('fromPrice').replaceAll('{n}', '${m.priceFrom}')),
          if (m.yearsExp != null && m.yearsExp! > 0) YmTag(l.t('yearsExpN').replaceAll('{n}', '${m.yearsExp}')),
          ...mechanicTags(l, m),
          for (final k in m.skills.take(4)) YmTag(l.t('sk_$k')),
          if (m.skills.length > 4) YmTag('+${m.skills.length - 4}'),
          if (m.brands.isNotEmpty) YmTag(m.brands.take(3).join(', ') + (m.brands.length > 3 ? '…' : '')),
          if (m.hours?.isNotEmpty == true) YmTag('🕘 ${m.hours}'),
        ]),
        Row(children: [
          if (m.phone != null)
            Expanded(child: YmBtn(l.t('call'), small: true, block: true, kind: YmBtnKind.accent, icon: Icons.call_rounded, onTap: () => callPhone(m.phone))),
          if (m.point != null && m.kind != 'mobile') ...[
            const SizedBox(width: 8),
            Expanded(child: YmBtn(l.t('routeBtn'), small: true, block: true, kind: YmBtnKind.ghost, icon: Icons.near_me_rounded, onTap: () => openNav(m.point!))),
          ],
          const SizedBox(width: 8),
          Expanded(child: YmBtn(l.t('more'), small: true, block: true, kind: YmBtnKind.ghost, onTap: () => showMasterSheet(context, m))),
        ]),
      ],
    );
  }
}

/// Rounded photo, or an icon on a soft square.
class _Avatar extends StatelessWidget {
  final String? url;
  final IconData icon;
  const _Avatar({this.url, required this.icon});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final fallback = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: p.muted),
    );
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: YmNetImage(url!, width: 52, height: 52, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
    );
  }
}

Future<void> showMasterSheet(BuildContext context, MechanicInfo m) => showYmSheet(context, MasterSheet(m: m));

/// Demo `masterSheet()`.
class MasterSheet extends ConsumerWidget {
  final MechanicInfo m;
  const MasterSheet({super.key, required this.m});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      if (m.photoUrl != null)
        GestureDetector(
          onTap: () => showPhotoViewer(context, [m.photoUrl!]),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(aspectRatio: 16 / 9, child: YmNetImage(m.photoUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())),
          ),
        ),
      Text(m.name, style: context.text.headlineSmall),
      Wrap(spacing: 8, runSpacing: 8, children: mechanicTags(l, m)),
      YmKv([
        (l.t('area'), m.area),
        (l.t('distance'), m.point == null ? null : fmtKm(m.distKm)),
        (l.t('hours'), m.hours),
        (l.t('rating'), '★ ${m.rating.toStringAsFixed(1)}${m.ordersDone > 0 ? ' · ${l.n('ordersDone', m.ordersDone)}' : ''}'),
        (l.t('phone'), fmtPhone(m.phone)),
        (l.t('skillsLbl'), m.skills.isEmpty ? null : [for (final k in m.skills) l.t('sk_$k')].join(', ')),
        (l.t('brandLbl'), m.brands.isEmpty ? null : m.brands.join(', ')),
        (l.t('priceFromLbl'), m.priceFrom == null ? null : '${m.priceFrom} ₼'),
        (l.t('yearsExpLbl'), m.yearsExp?.toString()),
      ]),
      if (m.note?.isNotEmpty == true) Text(m.note!, style: context.text.bodyLarge),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (m.phone != null) YmBtn(l.t('call'), icon: Icons.call_rounded, onTap: () => callPhone(m.phone)),
        if (m.point != null && m.kind != 'mobile') ...[
          YmBtn(l.t('routeBtn'), kind: YmBtnKind.ghost, icon: Icons.near_me_rounded, onTap: () => openNav(m.point!)),
          YmBtn(l.t('wazeGo'), kind: YmBtnKind.ghost, onTap: () => openNav(m.point!, waze: true)),
        ],
        YmBtn(l.t('findTow'), kind: YmBtnKind.ghost, onTap: () {
          Navigator.of(context).maybePop();
          showTowListSheet(context);
        }),
      ]),
      if (m.kind == 'garage' && ref.watch(sessionProvider).role != UserRole.mechanic)
        YmNote(l.t('garageNoCall')),
      if (m.ownerId != myUid) PersonRow(m.ownerId),
      MechanicParts(mechanicId: m.id),
      _Reviews(mechanicId: m.id),
      if (m.ownerId != myUid) _ReportLink(refType: 'mechanic', refId: m.id),
    ]);
  }
}

class MechanicDetailScreen extends ConsumerWidget {
  final String id;
  const MechanicDetailScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(mechanicsProvider);
    final m = async.valueOrNull?.where((e) => e.id == id).firstOrNull;
    return YmSheetPage(
      child: m == null
          ? Center(child: async.isLoading ? const YmSpinner() : YmEmpty(l.t('notFound')))
          : MasterSheet(m: m),
    );
  }
}

class _Reviews extends ConsumerWidget {
  final String? mechanicId, towId;
  const _Reviews({this.mechanicId, this.towId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Repo.reviewsFor(mechanicId: mechanicId, towId: towId),
      builder: (_, snap) {
        final list = snap.data ?? const [];
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          YmLbl(l.t('reviews')),
          const SizedBox(height: 8),
          for (final r in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: YmCard(gap: 4, children: [
                Text('★' * ((r['stars'] as num?)?.toInt() ?? 5), style: TextStyle(color: context.ym.accent)),
                if ((r['text'] as String?)?.isNotEmpty == true) Text(r['text'] as String),
              ]),
            ),
        ]);
      },
    );
  }
}

/// "Report" link → complaint for the admin queue.
class _ReportLink extends ConsumerWidget {
  final String refType, refId;
  const _ReportLink({required this.refType, required this.refId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return Center(
      child: TextButton(
        onPressed: () async {
          final r = await ymPrompt(context, title: l.t('reportMaster'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
          if (r == null) return;
          final ok = await Backend.report(refType, refId, r);
          if (context.mounted) ymToast(context, l.t(ok ? 'reportSent' : 'errNetwork'));
        },
        child: Text(l.t('reportMaster'), style: TextStyle(color: context.muted, fontSize: 13)),
      ),
    );
  }
}

// ═════════════════════════ Tow tab ═════════════════════════

class TowScreen extends ConsumerStatefulWidget {
  const TowScreen({super.key});
  @override
  ConsumerState<TowScreen> createState() => _TowScreenState();
}

class _TowScreenState extends ConsumerState<TowScreen> {
  bool freeOnly = false;

  /// near | cheap | fast | rating
  String sort = 'near';

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(towProvider);
    final mine = ref.watch(myTowProvider).valueOrNull;
    final all = async.valueOrNull ?? const <TowInfo>[];
    final list = [for (final t in all) if (!freeOnly || t.availableNow) t]..sort((a, b) => a.top != b.top
        ? (a.top ? -1 : 1)
        : switch (sort) {
            'rating' => b.rating.compareTo(a.rating),
            'cheap' => (a.priceFrom ?? 1 << 30).compareTo(b.priceFrom ?? 1 << 30),
            'fast' => (a.etaMin ?? 1 << 30).compareTo(b.etaMin ?? 1 << 30),
            _ => a.distKm.compareTo(b.distKm),
          });
    // Nearest free truck with a phone: one tap to call when stuck.
    final nearest = ([for (final t in all) if (t.availableNow && t.phone != null && t.point != null) t]
          ..sort((a, b) => a.distKm.compareTo(b.distKm)))
        .firstOrNull;
    return YmPage(
      title: l.t('towTitle'),
      onRefresh: () async {
        ref.invalidate(towProvider);
        ref.invalidate(myTowProvider);
      },
      children: [
        _StuckCard(nearest: nearest),
        Row(children: [
          Expanded(
            child: YmBigTile(
              icon: Icons.local_shipping_rounded,
              label: l.t('all'),
              sub: '${all.length}',
              selected: !freeOnly,
              onTap: () => setState(() => freeOnly = false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: YmBigTile(
              icon: Icons.check_circle_rounded,
              label: l.t('availableNow'),
              sub: '${all.where((t) => t.availableNow).length}',
              selected: freeOnly,
              onTap: () => setState(() => freeOnly = !freeOnly),
            ),
          ),
        ]),
        _ResultsBar(
          label: l.n('towsN', list.length),
          sort: sort,
          options: [('near', l.t('sortNear')), ('cheap', l.t('sortCheap')), ('fast', l.t('sortFast')), ('rating', l.t('sortRating'))],
          onSort: (v) => setState(() => sort = v),
        ),
        if (async.isLoading && !async.hasValue)
          for (var i = 0; i < 3; i++) const YmSkeleton(height: 140)
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(towProvider))
        else if (list.isEmpty)
          YmEmptyBox(l.t('noTows'))
        else
          for (final t in list) TowCard(t: t),
        _JoinStrip(
          icon: Icons.local_shipping_outlined,
          text: mine == null ? l.t('towCtaNew') : (mine.verified ? l.t('towCtaMine') : l.t('towCtaReview')),
          button: mine == null ? l.t('openPage') : l.t('editMyPage'),
          onTap: () => showTowForm(context),
        ),
        YmNote(l.t('towPayNote')),
      ],
    );
  }
}

/// Red "stuck on the road?" card: call the nearest free tow truck.
class _StuckCard extends ConsumerWidget {
  final TowInfo? nearest;
  const _StuckCard({this.nearest});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final t = nearest;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sos, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.t('stuckTitle'), style: TextStyle(color: p.onSos, fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text(t == null ? l.t('stuckNobody') : l.t('stuckSub'), style: TextStyle(color: p.onSos.withValues(alpha: .9), fontSize: 13)),
        const SizedBox(height: 12),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.mediumImpact();
              if (t != null) {
                callPhone(t.phone);
              } else {
                context.push('/sos/new');
              }
            },
            child: SizedBox(
              height: 46,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(t == null ? Icons.sos_rounded : Icons.phone_in_talk_rounded, color: p.sos, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    t == null ? l.t('stuckAsk') : '${l.t('stuckCall')} · ${fmtKm(t.distKm)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.sos, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Tow card: name, rating · distance · area, free/busy, prices in boxes, Call + WhatsApp.
class TowCard extends ConsumerWidget {
  final TowInfo t;
  const TowCard({super.key, required this.t});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final mine = t.ownerId != null && t.ownerId == myUid;
    return YmCard(
      borderColor: t.top ? p.accent : null,
      borderWidth: t.top ? 2 : 1,
      onTap: () => showTowSheet(context, t),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Avatar(icon: Icons.local_shipping_rounded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                if (t.top) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill('TOP', kind: YmPillKind.vip)),
                if (t.top) const WidgetSpan(child: SizedBox(width: 6)),
                TextSpan(text: t.name),
                if (mine) const WidgetSpan(child: SizedBox(width: 6)),
                if (mine) WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('yours'))),
              ]), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text.rich(TextSpan(children: [
                const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.star_rounded, size: 15, color: Color(0xFFE0A800))),
                TextSpan(text: ' ${t.rating.toStringAsFixed(1)}'),
                if (t.point != null) TextSpan(text: ' · ${fmtKm(t.distKm)}'),
                if (t.area?.isNotEmpty == true) TextSpan(text: ' · ${t.area}'),
                if (t.hours?.isNotEmpty == true) TextSpan(text: ' · ${t.hours}'),
              ]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
            ]),
          ),
          const SizedBox(width: 6),
          YmStatusPill(t.availableNow ? l.t('availableNow') : l.t('busy'), kind: t.availableNow ? YmPillKind.free : YmPillKind.busy),
        ]),
        if (t.priceFrom != null || t.priceKm != null || t.etaMin != null)
          Row(children: [
            for (final (n, (v, cap)) in [
              if (t.priceFrom != null) ('${t.priceFrom} ₼', l.t('startPrice')),
              if (t.priceKm != null) ('${fmtNum(t.priceKm!)} ₼', l.t('perKm')),
              if (t.etaMin != null) ('~${t.etaMin} ${l.t('minShort')}', l.t('etaShort')),
              if (t.maxBikes != null && t.maxBikes! > 1) ('${t.maxBikes}', l.t('bikesShort')),
            ].indexed) ...[
              if (n > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                  child: Column(children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                    Text(cap, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: p.muted)),
                  ]),
                ),
              ),
            ],
          ]),
        if (t.priceLines.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final line in t.priceLines.take(3))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                child: Text(line, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
              ),
          ]),
        if (t.phone != null)
          Row(children: [
            Expanded(child: YmBtn(l.t('call'), small: true, block: true, kind: YmBtnKind.accent, icon: Icons.call_rounded, onTap: () => callPhone(t.phone))),
            const SizedBox(width: 8),
            Expanded(child: YmBtn('WhatsApp', small: true, block: true, kind: YmBtnKind.ok, icon: Icons.chat_rounded, onTap: () => openWhatsApp(t.phone))),
          ]),
      ],
    );
  }
}

Future<void> showTowSheet(BuildContext context, TowInfo t) => showYmSheet(context, TowSheet(t: t));

/// Demo `towSheet()`: prices, details, big phone, call/copy.
class TowSheet extends ConsumerWidget {
  final TowInfo t;
  const TowSheet({super.key, required this.t});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final mine = t.ownerId != null && t.ownerId == myUid;
    return YmSheetBody(children: [
      Row(children: [
        const TruckTile(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.name, style: context.text.headlineSmall),
            const SizedBox(height: 4),
            YmStatusPill(t.availableNow ? l.t('availableNow') : l.t('busy'), kind: t.availableNow ? YmPillKind.free : YmPillKind.busy),
          ]),
        ),
      ]),
      if (t.priceLines.isNotEmpty)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          YmLbl(l.t('prices')),
          const SizedBox(height: 6),
          YmCard(gap: 6, children: [
            for (final p in t.priceLines) Text(p, style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ]),
      YmKv([
        (l.t('truck'), t.truckType == null ? null : l.t('truck_${t.truckType}')),
        (l.t('area'), t.area),
        (l.t('hours'), t.hours),
        (l.t('distance'), t.point == null ? null : fmtKm(t.distKm)),
        (l.t('priceFromLbl'), t.priceFrom == null ? null : '${t.priceFrom} ₼'),
        (l.t('priceKmLbl'), t.priceKm == null ? null : '${fmtNum(t.priceKm!)} ₼'),
        (l.t('etaLbl'), t.etaMin == null ? null : '~${t.etaMin}'),
        (l.t('maxBikesLbl'), t.maxBikes?.toString()),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('phone')),
        const SizedBox(height: 4),
        SelectableText(fmtPhone(t.phone), style: ymDisplay(context, 30)),
      ]),
      Row(children: [
        Expanded(child: YmBtn(l.t('call'), emoji: '📞', kind: YmBtnKind.accent, block: true, onTap: () => callPhone(t.phone))),
        const SizedBox(width: 8),
        YmBtn(l.t('copy'), kind: YmBtnKind.ghost, onTap: () => _copyPhone(context, l, t.phone)),
        if (mine) ...[
          const SizedBox(width: 8),
          YmBtn(l.t('edit'), kind: YmBtnKind.ghost, onTap: () {
            Navigator.of(context).maybePop();
            showTowForm(context);
          }),
        ],
      ]),
      Text(l.t('agreeDirect'), style: TextStyle(fontSize: 13, color: context.muted)),
      _Reviews(towId: t.id),
      if (!mine) _ReportLink(refType: 'tow', refId: t.id),
    ]);
  }
}

class TowDetailScreen extends ConsumerWidget {
  final String id;
  const TowDetailScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(towProvider);
    final t = async.valueOrNull?.where((e) => e.id == id).firstOrNull;
    return YmSheetPage(
      child: t == null ? Center(child: async.isLoading ? const YmSpinner() : YmEmpty(l.t('notFound'))) : TowSheet(t: t),
    );
  }
}

Future<void> showTowListSheet(BuildContext context) => showYmSheet(context, const TowListSheet());

/// Demo `towListSheet()`.
class TowListSheet extends ConsumerWidget {
  const TowListSheet({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(towProvider);
    final list = async.valueOrNull ?? const <TowInfo>[];
    return YmSheetBody(children: [
      Text(l.t('nearTowsLbl'), style: context.text.headlineSmall),
      Text(l.t('nearTowsSub'), style: TextStyle(fontSize: 13, color: context.muted)),
      if (async.isLoading && !async.hasValue)
        const Center(child: YmSpinner())
      else if (list.isEmpty)
        YmEmptyBox(l.t('noTows'))
      else
        for (final t in list) TowCard(t: t),
    ]);
  }
}

class TowListScreen extends StatelessWidget {
  const TowListScreen({super.key});
  @override
  Widget build(BuildContext context) => const YmSheetPage(child: TowListSheet());
}

// ═════════════════════════ Tow page form ═════════════════════════

Future<void> showTowForm(BuildContext context) => showYmSheet(context, const TowForm());

class TowEditScreen extends StatelessWidget {
  const TowEditScreen({super.key});
  @override
  Widget build(BuildContext context) => const YmSheetPage(child: TowForm(asPage: true));
}

/// Demo `towForm()`: name, phone, truck chips, area, editable price lines,
/// hours, note, availability.
class TowForm extends ConsumerStatefulWidget {
  final bool asPage;
  const TowForm({super.key, this.asPage = false});
  @override
  ConsumerState<TowForm> createState() => _TowFormState();
}

class _TowFormState extends ConsumerState<TowForm> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final area = TextEditingController();
  final hours = TextEditingController();
  final eta = TextEditingController(), priceFrom = TextEditingController();
  final priceKm = TextEditingController(), maxBikes = TextEditingController();
  final List<TextEditingController> prices = [];
  String truck = 'platform';
  bool free = true;
  LatLng? place;
  String? id;
  bool loaded = false, saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, area, hours, eta, priceFrom, priceKm, maxBikes, ...prices]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(TowInfo? t, L10n l) {
    if (loaded) return;
    loaded = true;
    if (t == null) {
      phone.text = fmtPhone(ref.read(profilePhoneProvider));
      prices.addAll([TextEditingController(text: '${l.t('inCity')}: '), TextEditingController(text: '${l.t('outCity')}: ')]);
      return;
    }
    id = t.id;
    place = t.point;
    name.text = t.name;
    phone.text = fmtPhone(t.phone);
    area.text = t.area ?? '';
    hours.text = t.hours ?? '';
    truck = t.truckType ?? 'platform';
    free = t.availableNow;
    eta.text = t.etaMin?.toString() ?? '';
    priceFrom.text = t.priceFrom?.toString() ?? '';
    priceKm.text = t.priceKm == null ? '' : fmtNum(t.priceKm!);
    maxBikes.text = t.maxBikes?.toString() ?? '';
    prices.addAll(t.priceLines.map((e) => TextEditingController(text: e)));
    if (prices.isEmpty) prices.add(TextEditingController());
  }

  void _close() => widget.asPage ? (context.canPop() ? context.pop() : context.go('/tow')) : Navigator.of(context).pop();

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    final clean = prices.map((c) => c.text.trim()).where((p) => p.isNotEmpty && !RegExp(r':\s*$').hasMatch(p)).toList();
    if (name.text.trim().isEmpty) return ymToast(context, l.t('errCompany'));
    if (!isValidPhone(phone.text)) return ymToast(context, l.t('errPhone'));
    if (clean.isEmpty) return ymToast(context, l.t('needOnePrice'));
    if (place == null) return ymToast(context, l.t('errPickPlace'));
    setState(() => saving = true);
    final ok = await Repo.saveTowProfile(
      id: id,
      name: name.text.trim(),
      truckType: truck,
      area: area.text.trim(),
      priceLines: clean,
      hours: hours.text.trim(),
      phone: normalizePhone(phone.text),
      available: free,
      at: place,
      etaMin: _int(eta, 1, 600),
      priceFrom: _int(priceFrom, 0, 100000),
      priceKm: (() {
        final v = double.tryParse(priceKm.text.trim().replaceAll(',', '.'));
        return v == null || v < 0 || v > 1000 ? null : v;
      })(),
      maxBikes: _int(maxBikes, 1, 20),
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (!ok) return ymToast(context, l.t('errGeneric'));
    if (ref.read(sessionProvider).role != UserRole.tow) ref.read(sessionProvider.notifier).setRole(UserRole.tow);
    ref.invalidate(myTowProvider);
    ref.invalidate(towProvider);
    final messenger = ScaffoldMessenger.of(context);
    final isNew = id == null;
    final router = GoRouter.of(context);
    // New page: it goes public as soon as the subscription is active.
    final needsSub = isNew && !await ref.read(freeModeProvider.future) && !(await Repo.mySubscription('tow')).live;
    if (!mounted) return;
    if (needsSub) {
      messenger.showSnackBar(SnackBar(content: Text(l.t('pageSavedSubscribe'))));
      if (widget.asPage) return router.go('/billing/tow');
      _close();
      router.push('/billing/tow');
      return;
    }
    _close();
    messenger.showSnackBar(SnackBar(content: Text(l.t(isNew ? 'pageOpened' : 'pageUpdated'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(myTowProvider);
    if (async.isLoading && !loaded) return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    // Unknown whether a page exists: an empty form would look like a new one.
    if (async.hasError && !loaded) {
      return Padding(
          padding: const EdgeInsets.all(24),
          child: YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(myTowProvider)));
    }
    _fill(async.valueOrNull, l);
    return YmSheetBody(children: [
      Text(id == null ? l.t('towFormTitleNew') : l.t('towFormTitleEdit'), style: context.text.headlineSmall),
      Text(l.t('towFormSub'), style: TextStyle(fontSize: 13, color: context.muted)),
      if (async.valueOrNull case final t? when t.suspended)
        YmNotice(l.t('billSuspended'), tone: YmTone.danger)
      else if (async.valueOrNull case final t?) ...[
        const SubscriptionTile(kind: 'tow'),
        if (t.verified) PageTopCard(pageId: t.id, topUntil: t.topUntil),
      ],
      YmField(label: l.t('nameCompany'), hint: l.t('towNameHint'), ctrl: name, maxLength: 40),
      YmField(label: l.t('phone'), hint: '+994 50 000 00 00', ctrl: phone, keyboard: TextInputType.phone, maxLength: 20),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('truckKind')),
        const SizedBox(height: 6),
        YmSegmented<String>(
          value: truck,
          onChanged: (v) => setState(() => truck = v),
          options: [for (final k in ['platform', 'van', 'universal']) (k, l.t('truck_$k'))],
        ),
      ]),
      YmField(label: l.t('workArea'), hint: l.t('workAreaHint'), ctrl: area, maxLength: 50),
      YmLocationField(label: l.t('towBase'), value: place, onChanged: (v) => setState(() => place = v)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: YmField(label: l.t('priceFromLbl'), hint: '25', ctrl: priceFrom, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 6)),
        const SizedBox(width: 8),
        Expanded(child: YmField(label: l.t('priceKmLbl'), hint: '1', ctrl: priceKm, keyboard: const TextInputType.numberWithOptions(decimal: true), maxLength: 6)),
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: YmField(label: l.t('etaLbl'), hint: '20', ctrl: eta, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 3)),
        const SizedBox(width: 8),
        Expanded(child: YmField(label: l.t('maxBikesLbl'), hint: '1', ctrl: maxBikes, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 2)),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        YmLbl(l.t('pricesAny')),
        const SizedBox(height: 6),
        for (var i = 0; i < prices.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(child: YmField(hint: l.t('priceLineHint'), ctrl: prices[i], maxLength: 50)),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 44)),
                  onPressed: () => setState(() => prices.removeAt(i).dispose()),
                  child: Text('×', style: TextStyle(fontSize: 18, color: context.muted)),
                ),
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: YmBtn(l.t('addPriceLine'), kind: YmBtnKind.ghost, small: true, onTap: () => setState(() => prices.add(TextEditingController()))),
        ),
      ]),
      YmField(label: l.t('hours'), hint: '24/7', ctrl: hours, maxLength: 30),
      YmCard(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('freeSwitch'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(l.t('freeSwitchSub'), style: TextStyle(fontSize: 13, color: context.muted)),
            ]),
          ),
          Switch(value: free, onChanged: (v) => setState(() => free = v)),
        ]),
      ]),
      if (id == null) YmNote(l.t('billFormNote')),
      YmBtn(id == null ? l.t('openPageFree') : l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: _close),
    ]);
  }
}

// ═════════════════════════ Master page form ═════════════════════════

Future<void> showMasterForm(BuildContext context) => showYmSheet(context, const MasterForm());

/// Demo `ustaEdit()`: name, phone, area, hours, engines served, how they
/// work (workshop / on call), note. Also used for joining as a mechanic.
class MasterForm extends ConsumerStatefulWidget {
  final bool asPage;
  const MasterForm({super.key, this.asPage = false});
  @override
  ConsumerState<MasterForm> createState() => _MasterFormState();
}

class _MasterFormState extends ConsumerState<MasterForm> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final area = TextEditingController();
  final hours = TextEditingController();
  final note = TextEditingController();
  final priceFrom = TextEditingController(), yearsExp = TextEditingController();
  final Set<String> skills = {};
  final List<String> brands = [];
  final Set<String> sel = {};
  String kind = 'garage';
  LatLng? place;
  String? photo;
  bool uploading = false;
  String? id;
  bool loaded = false, saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, area, hours, note, priceFrom, yearsExp]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(MechProfile? mp) {
    if (loaded) return;
    loaded = true;
    if (mp == null) {
      name.text = ref.read(profileNameProvider);
      phone.text = fmtPhone(ref.read(profilePhoneProvider));
      return;
    }
    id = mp.id;
    kind = mp.kind;
    place = mp.addr;
    photo = mp.photoUrl;
    name.text = mp.displayName;
    phone.text = fmtPhone(mp.phone);
    area.text = mp.area ?? '';
    hours.text = mp.hours ?? '';
    note.text = mp.note ?? '';
    priceFrom.text = mp.priceFrom?.toString() ?? '';
    yearsExp.text = mp.yearsExp?.toString() ?? '';
    skills.addAll(mp.skills.where(mechSkills.contains));
    brands.addAll(mp.brands);
    // Pages from before engine types keep serving both until edited.
    sel.addAll(servedEngines(mp.services));
  }

  void _close() => widget.asPage ? (context.canPop() ? context.pop() : context.go('/masters')) : Navigator.of(context).pop();

  Future<void> _pickPhoto() async {
    setState(() => uploading = true);
    final urls = await pickAndUpload(context, ref.read(l10nProvider), 'avatars', max: 1);
    if (!mounted) return;
    setState(() {
      uploading = false;
      if (urls.isNotEmpty) photo = urls.first;
    });
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    if (name.text.trim().isEmpty) return ymToast(context, l.t('errName'));
    if (!isValidPhone(phone.text)) return ymToast(context, l.t('errPhone'));
    if (sel.isEmpty) return ymToast(context, l.t('needOneEngine'));
    if (kind != 'mobile' && place == null) return ymToast(context, l.t('errPickPlace'));
    setState(() => saving = true);
    final ok = await Repo.saveMechanicProfile(
      id: id,
      kind: kind,
      displayName: name.text.trim(),
      services: engines.where(sel.contains).toList(),
      area: area.text.trim(),
      hours: hours.text.trim(),
      phone: normalizePhone(phone.text),
      note: note.text.trim(),
      photoUrl: photo,
      addr: kind == 'mobile' ? null : place,
      skills: mechSkills.where(skills.contains).toList(),
      brands: brands,
      priceFrom: _int(priceFrom, 0, 100000),
      yearsExp: _int(yearsExp, 0, 70),
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (!ok) return ymToast(context, l.t('errGeneric'));
    if (ref.read(sessionProvider).role != UserRole.mechanic) ref.read(sessionProvider.notifier).setRole(UserRole.mechanic);
    ref.invalidate(myMechProvider);
    ref.invalidate(mechanicsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final isNew = id == null;
    final router = GoRouter.of(context);
    // New page: it goes public as soon as the subscription is active.
    final needsSub = isNew && !await ref.read(freeModeProvider.future) && !(await Repo.mySubscription('mechanic')).live;
    if (!mounted) return;
    if (needsSub) {
      messenger.showSnackBar(SnackBar(content: Text(l.t('pageSavedSubscribe'))));
      if (widget.asPage) return router.go('/billing/mechanic');
      _close();
      router.push('/billing/mechanic');
      return;
    }
    _close();
    messenger.showSnackBar(SnackBar(content: Text(l.t('masterUpdated'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(myMechProvider);
    if (async.isLoading && !loaded) return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    if (async.hasError && !loaded) {
      return Padding(
          padding: const EdgeInsets.all(24),
          child: YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(myMechProvider)));
    }
    _fill(async.valueOrNull);
    return YmSheetBody(children: [
      Text(id == null ? l.t('joinAsMaster') : l.t('myMasterPage'), style: context.text.headlineSmall),
      if (async.valueOrNull case final mp? when mp.status == 'suspended' || mp.status == 'rejected')
        YmNotice(mp.statusReason ?? l.t('billSuspended'), tone: YmTone.danger)
      else if (async.valueOrNull case final mp?) ...[
        const SubscriptionTile(kind: 'mechanic'),
        if (mp.approved) PageTopCard(pageId: mp.id, topUntil: mp.topUntil),
      ],
      Row(children: [
        GestureDetector(
          onTap: uploading ? null : _pickPhoto,
          child: Container(
            width: 72,
            height: 72,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: context.ym.soft, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.ym.line)),
            child: uploading
                ? const Center(child: YmSpinner())
                : photo != null
                    ? YmNetImage(photo!, fit: BoxFit.cover)
                    : Icon(Icons.add_a_photo_outlined, color: context.muted),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(l.t('workshopPhoto'), style: TextStyle(color: context.muted, fontWeight: FontWeight.w600))),
      ]),
      YmField(label: l.t('garageName'), hint: l.t('garageHint'), ctrl: name, maxLength: 40),
      YmField(label: l.t('phone'), hint: '+994 50 000 00 00', ctrl: phone, keyboard: TextInputType.phone, maxLength: 20),
      YmField(label: l.t('area'), hint: l.t('areaHintDemo'), ctrl: area, maxLength: 50),
      YmField(label: l.t('hours'), hint: l.t('hoursHint'), ctrl: hours, maxLength: 30),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('enginesServed')),
        const SizedBox(height: 6),
        EnginePicker(
          multi: true,
          selected: sel,
          title: (e) => l.t('engT_$e'),
          subtitle: (e) => l.t('engMechSub_$e'),
          onTap: (e) => setState(() => sel.contains(e) ? sel.remove(e) : sel.add(e)),
        ),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        YmLbl(l.t('skillsLbl')),
        const SizedBox(height: 6),
        skillGrid(l, selected: skills.contains, onTap: (k) => setState(() => skills.contains(k) ? skills.remove(k) : skills.add(k))),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('brandsLbl')),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final b in brands)
            InputChip(label: Text(b), onDeleted: () => setState(() => brands.remove(b))),
          if (brands.length < 20)
            ActionChip(
              label: Text(l.t('addBrand')),
              onPressed: () async {
                final r = await pickMotoBrand(context, allowOther: true);
                final v = r?.value?.trim();
                if (v == null || v.isEmpty || brands.contains(v) || !mounted) return;
                setState(() => brands.add(v.length > 30 ? v.substring(0, 30) : v));
              },
            ),
        ]),
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: YmField(label: l.t('priceFromLbl'), hint: '15', ctrl: priceFrom, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 6)),
        const SizedBox(width: 8),
        Expanded(child: YmField(label: l.t('yearsExpLbl'), hint: '5', ctrl: yearsExp, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 2)),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('mechKind')),
        const SizedBox(height: 6),
        YmSegmented<String>(
          value: kind,
          onChanged: (v) => setState(() => kind = v),
          options: [for (final k in ['garage', 'mobile', 'both']) (k, l.t('kind_$k'))],
        ),
        const SizedBox(height: 6),
        Text(l.t('kindHint_$kind'), style: TextStyle(fontSize: 12.5, color: context.muted, height: 1.35)),
      ]),
      if (kind == 'mobile')
        YmNote(l.t('mobileNoPlace'))
      else
        YmLocationField(label: l.t('garagePlace'), value: place, onChanged: (v) => setState(() => place = v)),
      YmField(label: l.t('note'), hint: l.t('masterNoteHint'), ctrl: note, maxLines: 3, minLines: 2, maxLength: 200),
      if (id == null) YmNote(l.t('billFormNote')),
      YmBtn(id == null ? l.t('openPageFree') : l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: _close),
    ]);
  }
}
