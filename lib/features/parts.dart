import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/pickers.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show confirmBlockUser;
import 'directory_tow.dart' show showMasterForm;
import 'marketplace.dart' show PhotoCarousel, fmtPrice;

/// Spare parts sold by mechanics. Same ids as mech_parts.category.
const partCats = [
  'engine', 'carb', 'exhaust', 'electrics', 'battery', 'chain',
  'brakes', 'tires', 'suspension', 'body', 'oils', 'other',
];

IconData partIcon(String c) => switch (c) {
      'engine' => Icons.settings_rounded,
      'carb' => Icons.local_gas_station_rounded,
      'exhaust' => Icons.air_rounded,
      'electrics' => Icons.electrical_services_rounded,
      'battery' => Icons.battery_charging_full_rounded,
      'chain' => Icons.link_rounded,
      'brakes' => Icons.do_not_step_rounded,
      'tires' => Icons.trip_origin_rounded,
      'suspension' => Icons.height_rounded,
      'body' => Icons.two_wheeler_rounded,
      'oils' => Icons.oil_barrel_rounded,
      _ => Icons.category_rounded,
    };

/// Two cards per row.
List<Widget> partRows(List<Part> list) => [
      for (var i = 0; i < list.length; i += 2)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: PartCard(e: list[i])),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < list.length ? PartCard(e: list[i + 1]) : const SizedBox()),
          ]),
        ),
    ];

Widget _catGrid(L10n l, {required String? value, required ValueChanged<String> onTap, Map<String, int>? counts}) => GridView.count(
      crossAxisCount: 4,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: counts == null ? 1.05 : .95,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      children: [
        for (final c in partCats)
          YmBigTile(
            square: true,
            icon: partIcon(c),
            label: l.t('pc_$c'),
            sub: counts == null ? null : '${counts[c] ?? 0}',
            selected: value == c,
            onTap: () => onTap(c),
          ),
      ],
    );

/// Opens the form for a mechanic with a public page; everyone else learns
/// that parts are sold from a mechanic page.
Future<void> addPart(BuildContext context, WidgetRef ref) async {
  final l = ref.read(l10nProvider);
  final MechProfile? mp;
  try {
    mp = await ref.read(myMechProvider.future);
  } catch (_) {
    if (context.mounted) ymToast(context, l.t('errNetwork'));
    return;
  }
  if (!context.mounted) return;
  if (mp == null) {
    if (ref.read(sessionProvider).role == UserRole.tow) return ymToast(context, l.t('partMechOnly'));
    final ok = await ymConfirm(context,
        title: l.t('partMechOnly'), body: l.t('partMechOnlyBody'), confirm: l.t('joinAsMaster'), cancel: l.t('cancel'));
    if (ok && context.mounted) await showMasterForm(context);
    return;
  }
  if (!mp.approved) return ymToast(context, l.t('partNeedPage'));
  await showPartForm(context, mp.id);
}

// ═════════════════════════ Market tab · parts ═════════════════════════

class PartsView extends ConsumerStatefulWidget {
  final Widget segment;
  const PartsView({super.key, required this.segment});
  @override
  ConsumerState<PartsView> createState() => _PartsViewState();
}

class _PartsViewState extends ConsumerState<PartsView> {
  String q = '', sort = 'new';
  String? cat, cond;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(partsProvider);
    final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final pool = [
      for (final e in async.valueOrNull ?? const <Part>[])
        if ((cond == null || e.condition == cond) &&
            words.every('${e.title} ${e.fits ?? ''} ${e.desc ?? ''} ${l.t('pc_${e.category}')} ${e.mechName ?? ''}'.toLowerCase().contains))
          e
    ];
    final counts = <String, int>{};
    for (final e in pool) {
      counts[e.category] = (counts[e.category] ?? 0) + 1;
    }
    final list = [for (final e in pool) if (cat == null || e.category == cat) e]
      ..sort((a, b) => a.inStock != b.inStock
          ? (a.inStock ? -1 : 1)
          : switch (sort) {
              'cheap' => a.priceAzn.compareTo(b.priceAzn),
              'exp' => b.priceAzn.compareTo(a.priceAzn),
              _ => b.createdAt.compareTo(a.createdAt),
            });
    return YmPage(
      title: l.t('partsTitle'),
      actions: [YmBtn(l.t('partAddShort'), small: true, kind: YmBtnKind.accent, onTap: () => addPart(context, ref))],
      onRefresh: () async => ref.invalidate(partsProvider),
      header: Column(children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: YmSpace.page), child: widget.segment),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
          child: TextField(
            onChanged: (v) => setState(() => q = v.trim()),
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(hintText: l.t('partSearch'), prefixIcon: const Icon(Icons.search_rounded)),
          ),
        ),
      ]),
      children: [
        _catGrid(l, value: cat, counts: counts, onTap: (c) => setState(() => cat = cat == c ? null : c)),
        YmSegmented<String?>(
          value: cond,
          onChanged: (v) => setState(() => cond = v),
          options: [(null, l.t('partAll')), ('new', l.t('cond_new')), ('used', l.t('cond_used'))],
        ),
        Row(children: [
          Expanded(child: YmLbl(l.f('partsN', {'n': '${list.length}'}))),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: sort,
              borderRadius: BorderRadius.circular(12),
              dropdownColor: p.surface,
              style: TextStyle(fontSize: 14, color: p.ink, fontFamily: YmFonts.body),
              items: [for (final s in ['new', 'cheap', 'exp']) DropdownMenuItem(value: s, child: Text(l.t('sort_$s')))],
              onChanged: (v) => setState(() => sort = v ?? 'new'),
            ),
          ),
        ]),
        if (async.isLoading && !async.hasValue)
          const Row(children: [Expanded(child: YmSkeleton(height: 220)), SizedBox(width: 10), Expanded(child: YmSkeleton(height: 220))])
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(partsProvider))
        else if (list.isEmpty)
          YmEmptyBox(l.t('noParts'))
        else
          ...partRows(list),
        YmNote(l.t('partSellHint')),
      ],
    );
  }
}

class PartCard extends ConsumerWidget {
  final Part e;
  const PartCard({super.key, required this.e});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final sub = TextStyle(fontSize: 12, color: p.muted);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showYmSheet(context, PartSheet(e: e)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(fit: StackFit.expand, children: [
              Opacity(opacity: e.inStock ? 1 : .45, child: _PartImage(e: e)),
              Positioned(
                left: 8,
                top: 8,
                child: Wrap(spacing: 4, runSpacing: 4, children: [
                  if (e.blocked) YmStatusPill(l.t('partHidden'), kind: YmPillKind.sos),
                  if (!e.inStock) YmStatusPill(l.t('partSold'), kind: YmPillKind.busy),
                ]),
              ),
              Positioned(left: 0, right: 0, bottom: 0, child: PhotoCaption(fmtPrice(e.priceAzn), size: 21, icon: e.photos.length > 1 ? Icons.collections_rounded : null)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 3),
              Text([l.t('cond_${e.condition}'), if (e.fits?.isNotEmpty == true) e.fits!].join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
              if (e.mechName != null) Text('🔧 ${e.mechName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PartImage extends StatelessWidget {
  final Part e;
  const _PartImage({required this.e});
  @override
  Widget build(BuildContext context) {
    final blank = ColoredBox(color: context.ym.soft, child: Center(child: Icon(partIcon(e.category), size: 48, color: context.ym.muted)));
    return e.photos.isEmpty ? blank : YmNetImage(e.photos.first, fit: BoxFit.cover, errorBuilder: (_, __, ___) => blank);
  }
}

// ═════════════════════════ Part sheet ═════════════════════════

/// Deep link / complaint: `/part/:id`.
class PartScreen extends ConsumerWidget {
  final String id;
  const PartScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(partsProvider);
    final e = async.valueOrNull?.where((x) => x.id == id).firstOrNull;
    return YmSheetPage(
      child: e == null ? Center(child: async.isLoading ? const YmSpinner() : YmEmpty(l.t('partGone'))) : PartSheet(e: e),
    );
  }
}

class PartSheet extends ConsumerWidget {
  final Part e;
  const PartSheet({super.key, required this.e});

  Future<void> _delete(BuildContext context, WidgetRef ref, L10n l) async {
    final ok = await ymConfirm(context,
        title: l.t('partDelete'), body: e.title, confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!ok) return;
    final done = await Repo.deletePart(e.id);
    if (!context.mounted) return;
    if (!done) return ymToast(context, l.t('errNetwork'));
    refreshParts(ref);
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final mine = ref.watch(myMechProvider).valueOrNull?.id == e.mechanicId;
    final admin = ref.watch(sessionProvider.select((s) => s.isAdmin));
    final small = TextStyle(color: p.muted, fontSize: 13);
    return YmSheetBody(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(aspectRatio: 4 / 3, child: e.photos.isEmpty ? _PartImage(e: e) : PhotoCarousel(urls: e.photos)),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (e.blocked) YmStatusPill(l.t('partHidden'), kind: YmPillKind.sos),
        YmStatusPill(l.t(e.inStock ? 'partInStock' : 'partSold'), kind: e.inStock ? YmPillKind.free : YmPillKind.busy),
        YmTag(l.t('pc_${e.category}')),
        YmTag(l.t('cond_${e.condition}')),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(fmtPrice(e.priceAzn), style: ymDisplay(context, 34)),
        Text(e.title, style: context.text.headlineSmall),
      ]),
      YmKv([
        (l.t('partFits'), e.fits),
        (l.t('partSeller'), e.mechName),
        (l.t('area'), e.area),
        (l.t('phone'), fmtPhone(e.phone)),
      ]),
      if (e.desc?.isNotEmpty == true) Text(e.desc!, style: context.text.bodyLarge),
      if (mine)
        Row(children: [
          Expanded(
            child: YmBtn(l.t('edit'), block: true, kind: YmBtnKind.accent, onTap: () {
              Navigator.of(context).maybePop();
              showPartForm(context, e.mechanicId, part: e);
            }),
          ),
          const SizedBox(width: 8),
          YmBtn(l.t('delete'), kind: YmBtnKind.ghost, onTap: () => _delete(context, ref, l)),
        ])
      else ...[
        if (e.phone != null)
          Row(children: [
            Expanded(child: YmBtn(l.t('call'), block: true, kind: YmBtnKind.accent, icon: Icons.call_rounded, onTap: () => callPhone(e.phone))),
            const SizedBox(width: 8),
            Expanded(child: YmBtn('WhatsApp', block: true, kind: YmBtnKind.ok, icon: Icons.chat_rounded, onTap: () => openWhatsApp(e.phone))),
          ]),
        YmBtn(l.t('partMechPage'), block: true, kind: YmBtnKind.ghost, icon: Icons.handyman_rounded, onTap: () => context.push('/mechanic/${e.mechanicId}')),
      ],
      Center(
        child: Wrap(alignment: WrapAlignment.center, children: [
          TextButton(
            onPressed: () => Share.share('${e.title} · ${fmtPrice(e.priceAzn)}\n${AppConfig.siteUrl}/hisseler/${e.id}'),
            child: Text(l.t('shareLbl'), style: small),
          ),
          if (!mine)
            TextButton(
              onPressed: () async {
                final r = await ymPrompt(context, title: l.t('partReport'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
                if (r == null) return;
                final ok = await Backend.report('part', e.id, r);
                if (context.mounted) ymToast(context, l.t(ok ? 'reportSent' : 'errNetwork'));
              },
              child: Text(l.t('report'), style: small),
            ),
          if (!mine && e.ownerId != null)
            TextButton(
              onPressed: () async {
                if (!await confirmBlockUser(context, ref, e.ownerId!)) return;
                refreshParts(ref);
                if (context.mounted) Navigator.of(context).maybePop();
              },
              child: Text(l.t('blockSeller'), style: small),
            ),
          if (!mine && admin)
            TextButton(onPressed: () => _delete(context, ref, l), child: Text(l.t('delete'), style: TextStyle(color: p.sos, fontSize: 13))),
        ]),
      ),
    ]);
  }
}

// ═════════════════════════ On the mechanic's page ═════════════════════════

/// "Spare parts" on a mechanic's page: the first four, then all of them.
class MechanicParts extends ConsumerStatefulWidget {
  final String mechanicId;
  const MechanicParts({super.key, required this.mechanicId});
  @override
  ConsumerState<MechanicParts> createState() => _MechanicPartsState();
}

class _MechanicPartsState extends ConsumerState<MechanicParts> {
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final list = [
      for (final e in ref.watch(partsProvider).valueOrNull ?? const <Part>[])
        if (e.mechanicId == widget.mechanicId && e.inStock) e
    ];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      YmLbl('${l.t('partsTitle')} · ${list.length}'),
      for (final r in partRows(all ? list : list.take(4).toList())) Padding(padding: const EdgeInsets.only(top: 10), child: r),
      if (!all && list.length > 4)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: YmBtn(l.t('partShowAll'), kind: YmBtnKind.ghost, block: true, onTap: () => setState(() => all = true)),
        ),
    ]);
  }
}

// ═════════════════════════ My parts ═════════════════════════

class MyPartsScreen extends ConsumerWidget {
  const MyPartsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(myPartsProvider);
    final list = async.valueOrNull ?? const <Part>[];
    return YmScaffold(
      title: l.t('myParts'),
      actions: [IconButton(icon: const Icon(Icons.add_rounded), tooltip: l.t('partAdd'), onPressed: () => addPart(context, ref))],
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(myPartsProvider),
        child: ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
          if (async.isLoading && !async.hasValue)
            const Center(child: YmSpinner())
          else if (async.hasError && !async.hasValue)
            YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(myPartsProvider))
          else if (list.isEmpty)
            YmEmpty(l.t('noMyParts'), subtitle: l.t('noMyPartsSub'), icon: Icons.inventory_2_outlined, actionLabel: l.t('partAdd'), onAction: () => addPart(context, ref))
          else
            for (final r in partRows(list)) Padding(padding: const EdgeInsets.only(bottom: 10), child: r),
        ]),
      ),
    );
  }
}

// ═════════════════════════ Part form ═════════════════════════

Future<void> showPartForm(BuildContext context, String mechanicId, {Part? part}) =>
    showYmSheet(context, PartForm(mechanicId: mechanicId, part: part));

class PartForm extends ConsumerStatefulWidget {
  final String mechanicId;
  final Part? part;
  const PartForm({super.key, required this.mechanicId, this.part});
  @override
  ConsumerState<PartForm> createState() => _PartFormState();
}

class _PartFormState extends ConsumerState<PartForm> {
  late final cur = widget.part;
  late final title = TextEditingController(text: cur?.title);
  late final price = TextEditingController(text: cur?.priceAzn.toString());
  late final fits = TextEditingController(text: cur?.fits);
  late final desc = TextEditingController(text: cur?.desc);
  late String? cat = cur?.category;
  late String cond = cur?.condition ?? 'new';
  late bool inStock = cur?.inStock ?? true;
  late List<String> photos = [...?cur?.photos];
  bool saving = false;

  @override
  void dispose() {
    for (final c in [title, price, fits, desc]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _opt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    if (cat == null) return ymToast(context, l.t('partNeedCat'));
    if (title.text.trim().length < 2) return ymToast(context, l.t('partNeedName'));
    final pr = int.tryParse(price.text) ?? 0;
    if (pr <= 0) return ymToast(context, l.t('needPrice'));
    setState(() => saving = true);
    final err = await Repo.savePart(
      Part(
        id: cur?.id ?? nid(),
        mechanicId: widget.mechanicId,
        category: cat!,
        title: title.text.trim(),
        priceAzn: pr,
        condition: cond,
        fits: _opt(fits),
        desc: _opt(desc),
        photos: photos,
        inStock: inStock,
        createdAt: cur?.createdAt ?? DateTime.now(),
        ownerId: cur?.ownerId ?? myUid,
        mechName: cur?.mechName,
        phone: cur?.phone,
        area: cur?.area,
      ),
      isNew: cur == null,
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (err != null) return ymToast(context, l.t(err));
    refreshParts(ref);
    ymToast(context, l.t(cur == null ? 'partAdded' : 'saved'));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    Widget block(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [YmLbl(label), const SizedBox(height: 6), child]);
    return YmSheetBody(children: [
      Text(l.t(cur == null ? 'partAdd' : 'edit'), style: context.text.headlineSmall),
      block(l.t('photosLbl'), YmPhotoStrip(bucket: 'listings', photos: photos, max: 5, onChanged: (v) => setState(() => photos = v))),
      block('${l.t('partCat')} *', _catGrid(l, value: cat, onTap: (c) => setState(() => cat = c))),
      YmField(label: '${l.t('partName')} *', hint: l.t('partNameHint'), ctrl: title, maxLength: 80),
      YmField(
          label: '${l.t('priceLbl')} *',
          hint: '45',
          ctrl: price,
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 6),
      block(
        l.t('conditionLbl'),
        YmSegmented<String>(
          value: cond,
          onChanged: (v) => setState(() => cond = v),
          options: [for (final c in ['new', 'used']) (c, l.t('cond_$c'))],
        ),
      ),
      YmField(label: l.t('partFits'), hint: l.t('partFitsHint'), ctrl: fits, maxLength: 80),
      YmField(label: l.t('description'), hint: l.t('partDescHint'), ctrl: desc, maxLines: 4, minLines: 2, maxLength: 600),
      if (cur != null) YmSwitchRow(title: l.t('partInStock'), value: inStock, onChanged: (v) => setState(() => inStock = v)),
      Text(l.t('partPhoneNote'), style: TextStyle(fontSize: 12, color: context.ym.muted)),
      YmBtn(l.t(cur == null ? 'partPublish' : 'save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
    ]);
  }
}
