import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/art.dart';
import '../core/backend.dart';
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
import 'billing.dart' show PageTopCard, SubscriptionTile;

/// Selected service filter on the Masters tab (set from SOS sheets).
final servicesFilterProvider = StateProvider<String?>((_) => null);

Future<void> _copyPhone(BuildContext context, L10n l, String? phone) async {
  if (phone == null) return;
  await Clipboard.setData(ClipboardData(text: phone));
  if (context.mounted) ymToast(context, '${l.t('copied')}: ${fmtPhone(phone)}');
}

// ═════════════════════════ Masters tab ═════════════════════════

class MastersScreen extends ConsumerWidget {
  const MastersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final filter = ref.watch(servicesFilterProvider);
    final async = ref.watch(mechanicsProvider);
    final role = ref.watch(sessionProvider.select((s) => s.role));
    final all = async.valueOrNull ?? const <MechanicInfo>[];
    final list = all.where((m) => filter == null || m.services.contains(filter)).toList();
    final svcs = {...L10n.serviceIds, ...all.expand((m) => m.services)}.toList();

    return YmPage(
      title: l.t('mastersTitle'),
      subtitle: l.t('mastersSub'),
      onRefresh: () async => ref.invalidate(mechanicsProvider),
      header: YmChipBar(chips: [
        YmChip(label: l.t('all'), selected: filter == null, onTap: () => ref.read(servicesFilterProvider.notifier).state = null),
        for (final s in svcs)
          YmChip(label: l.problemName(s), selected: filter == s, onTap: () => ref.read(servicesFilterProvider.notifier).state = s),
      ]),
      children: [
        if (role == UserRole.mechanic)
          YmCta(text: l.t('workCtaText'), button: l.t('workCtaBtn'), onTap: () => context.push('/work'))
        else ...[
          YmCta(text: l.t('callCtaText'), button: l.t('callCtaBtn'), onTap: () => context.push('/call/new')),
          if (role == UserRole.rider)
            YmCard(children: [
              Row(children: [
                Expanded(child: Text(l.t('joinCta'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                const SizedBox(width: 12),
                YmBtn(l.t('joinAsMaster'), small: true, kind: YmBtnKind.ghost, onTap: () => showMasterForm(context)),
              ]),
            ]),
        ],
        if (async.isLoading && !async.hasValue)
          for (var i = 0; i < 3; i++) const YmSkeleton(height: 150)
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(mechanicsProvider))
        else if (list.isEmpty)
          YmEmptyBox(l.t('noMasterSvc'))
        else
          for (final m in list) MasterCard(m: m),
      ],
    );
  }
}

/// Demo masters `article.card`.
class MasterCard extends ConsumerWidget {
  final MechanicInfo m;
  const MasterCard({super.key, required this.m});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final mine = m.ownerId != null && m.ownerId == myUid;
    return YmCard(borderColor: m.top ? context.ym.accent : null, borderWidth: m.top ? 2 : 1, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Text.rich(TextSpan(children: [
            if (m.top) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill('TOP', kind: YmPillKind.vip)),
            if (m.top) const WidgetSpan(child: SizedBox(width: 6)),
            TextSpan(text: m.name),
            if (mine) const WidgetSpan(child: SizedBox(width: 6)),
            if (mine) WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('yours'))),
          ]), style: context.text.titleLarge),
        ),
        if (m.point != null) Text(fmtKm(m.distKm), style: ymDisplay(context, 21)),
      ]),
      YmMeta([m.area, m.hours, '★ ${m.rating.toStringAsFixed(1)}', if (m.online) l.t('online')]),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final s in m.services) YmTag(l.problemName(s))]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (m.phone != null) YmBtn(l.t('call'), small: true, onTap: () => callPhone(m.phone)),
        YmBtn(l.t('findTow'), small: true, kind: YmBtnKind.ghost, onTap: () => showTowListSheet(context)),
        YmBtn(l.t('more'), small: true, kind: YmBtnKind.ghost, onTap: () => showMasterSheet(context, m)),
      ]),
    ]);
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
            child: AspectRatio(aspectRatio: 16 / 9, child: Image.network(m.photoUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox())),
          ),
        ),
      Text(m.name, style: context.text.headlineSmall),
      YmKv([
        (l.t('area'), m.area),
        (l.t('distance'), m.point == null ? null : fmtKm(m.distKm)),
        (l.t('hours'), m.hours),
        (l.t('rating'), '★ ${m.rating.toStringAsFixed(1)}${m.ordersDone > 0 ? ' · ${l.n('ordersDone', m.ordersDone)}' : ''}'),
        (l.t('phone'), fmtPhone(m.phone)),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final s in m.services) YmTag(l.problemName(s))]),
      if (m.note?.isNotEmpty == true) Text(m.note!, style: context.text.bodyLarge),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (m.phone != null) YmBtn(l.t('call'), onTap: () => callPhone(m.phone)),
        if (m.point != null) YmBtn(l.t('wazeGo'), kind: YmBtnKind.ghost, onTap: () => openNav(m.point!, waze: true)),
        YmBtn(l.t('findTow'), kind: YmBtnKind.ghost, onTap: () {
          Navigator.of(context).maybePop();
          showTowListSheet(context);
        }),
      ]),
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

class TowScreen extends ConsumerWidget {
  const TowScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(towProvider);
    final mine = ref.watch(myTowProvider).valueOrNull;
    final list = async.valueOrNull ?? const <TowInfo>[];
    return YmPage(
      title: l.t('towTitle'),
      subtitle: l.t('towSub'),
      onRefresh: () async {
        ref.invalidate(towProvider);
        ref.invalidate(myTowProvider);
      },
      children: [
        YmCta(
          text: mine == null ? l.t('towCtaNew') : (mine.verified ? l.t('towCtaMine') : l.t('towCtaReview')),
          button: mine == null ? l.t('openPage') : l.t('editMyPage'),
          onTap: () => showTowForm(context),
        ),
        YmLbl(l.t('nearTowsLbl')),
        if (async.isLoading && !async.hasValue)
          for (var i = 0; i < 3; i++) const YmSkeleton(height: 140)
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(towProvider))
        else if (list.isEmpty)
          YmEmptyBox(l.t('noTows'))
        else
          for (final t in list) TowCard(t: t),
        YmNote(l.t('towPayNote')),
      ],
    );
  }
}

/// Demo `towCard()`.
class TowCard extends ConsumerWidget {
  final TowInfo t;
  const TowCard({super.key, required this.t});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final mine = t.ownerId != null && t.ownerId == myUid;
    return YmCard(borderColor: t.top ? context.ym.accent : null, borderWidth: t.top ? 2 : 1, children: [
      Row(children: [
        const TruckTile(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              if (t.top) const WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill('TOP', kind: YmPillKind.vip)),
              if (t.top) const WidgetSpan(child: SizedBox(width: 6)),
              TextSpan(text: t.name),
              if (mine) const WidgetSpan(child: SizedBox(width: 6)),
              if (mine) WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('yours'))),
            ]), style: context.text.titleLarge),
            YmMeta([if (t.truckType != null) l.t('truck_${t.truckType}'), t.area]),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (t.point != null) Text(fmtKm(t.distKm), style: ymDisplay(context, 21)),
          const SizedBox(height: 4),
          YmStatusPill(t.availableNow ? l.t('availableNow') : l.t('busy'), kind: t.availableNow ? YmPillKind.free : YmPillKind.busy),
        ]),
      ]),
      if (t.priceLines.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final p in t.priceLines) YmTag(p)]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (t.phone != null) YmBtn(fmtPhone(t.phone), emoji: '📞', small: true, kind: YmBtnKind.accent, onTap: () => callPhone(t.phone)),
        YmBtn(l.t('pageBtn'), small: true, kind: YmBtnKind.ghost, onTap: () => showTowSheet(context, t)),
      ]),
    ]);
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
  final List<TextEditingController> prices = [];
  String truck = 'platform';
  bool free = true;
  LatLng? place;
  String? id;
  bool loaded = false, saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, area, hours, ...prices]) {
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

/// Demo `ustaEdit()`: name, phone, area, hours, service chips incl. custom
/// ones with ×, note. Also used for joining as a mechanic.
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
  final newSvc = TextEditingController();
  final Set<String> sel = {};
  final List<String> custom = [];
  String kind = 'garage';
  LatLng? place;
  String? photo;
  bool uploading = false;
  String? id;
  bool loaded = false, saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, area, hours, note, newSvc]) {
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
    sel.addAll(mp.services);
    custom.addAll(mp.services.where((s) => !L10n.serviceIds.contains(s)));
  }

  void _addNew(L10n l) {
    final v = newSvc.text.trim();
    if (v.isEmpty) return;
    final exists = [...L10n.serviceIds, ...custom].where((s) => l.problemName(s).toLowerCase() == v.toLowerCase()).firstOrNull;
    setState(() {
      if (exists != null) {
        sel.add(exists);
      } else {
        custom.add(v);
        sel.add(v);
      }
      newSvc.clear();
    });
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
    if (sel.isEmpty) return ymToast(context, l.t('needOneService'));
    if (kind != 'mobile' && place == null) return ymToast(context, l.t('errPickPlace'));
    setState(() => saving = true);
    final order = [...L10n.serviceIds, ...custom].where(sel.contains).toList();
    final ok = await Repo.saveMechanicProfile(
      id: id,
      kind: kind,
      displayName: name.text.trim(),
      services: order,
      area: area.text.trim(),
      hours: hours.text.trim(),
      phone: normalizePhone(phone.text),
      note: note.text.trim(),
      photoUrl: photo,
      addr: kind == 'mobile' ? null : place,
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
                    ? Image.network(photo!, fit: BoxFit.cover)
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
        YmLbl(l.t('mechKind')),
        const SizedBox(height: 6),
        YmSegmented<String>(
          value: kind,
          onChanged: (v) => setState(() => kind = v),
          options: [for (final k in ['garage', 'mobile', 'both']) (k, l.t('kind_$k'))],
        ),
      ]),
      if (kind == 'mobile')
        YmNote(l.t('mobileNoPlace'))
      else
        YmLocationField(label: l.t('garagePlace'), value: place, onChanged: (v) => setState(() => place = v)),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        YmLbl(l.t('servicesPick')),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in L10n.serviceIds)
            YmChip(label: l.problemName(s), selected: sel.contains(s), onTap: () => setState(() => sel.contains(s) ? sel.remove(s) : sel.add(s))),
          for (final s in custom)
            YmChip(
              label: s,
              selected: sel.contains(s),
              onTap: () => setState(() => sel.contains(s) ? sel.remove(s) : sel.add(s)),
              onRemove: () => setState(() {
                custom.remove(s);
                sel.remove(s);
              }),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: YmField(hint: l.t('newServiceHint'), ctrl: newSvc, maxLength: 30, onSubmitted: (_) => _addNew(l))),
          const SizedBox(width: 8),
          YmBtn(l.t('add'), onTap: () => _addNew(l)),
        ]),
      ]),
      YmField(label: l.t('note'), hint: l.t('masterNoteHint'), ctrl: note, maxLines: 3, minLines: 2, maxLength: 200),
      if (id == null) YmNote(l.t('billFormNote')),
      YmBtn(id == null ? l.t('openPageFree') : l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: _close),
    ]);
  }
}
