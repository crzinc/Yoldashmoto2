import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/art.dart';
import '../core/backend.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/photos.dart';
import '../core/prefs.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

const listingTypes = ['moto', 'moped', 'scooter', 'electro'];

/// Ids of listings created on this device in local preview mode.
final _demoMine = StateProvider<Set<String>>((_) => {});

bool isMyListing(WidgetRef ref, Listing e) =>
    hasSupabase ? (e.sellerId != null && e.sellerId == myUid) : ref.read(_demoMine).contains(e.id);

/// "11 900 ₼" (space thousands, as in the demo).
String fmtPrice(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '$b ₼';
}

String fmtNum(int v) => fmtPrice(v).replaceAll(' ₼', '');

Future<void> toggleFavorite(WidgetRef ref, String id) async {
  final s = {...ref.read(favoritesProvider)};
  final on = !s.contains(id);
  on ? s.add(id) : s.remove(id);
  ref.read(favoritesProvider.notifier).state = s;
  HapticFeedback.selectionClick();
  await Prefs.setList(Prefs.favs, s.toList());
  await Repo.setFavorite(id, on);
}

Color listingColor(Listing e) => colorOfHex(e.color, seed: e.id);
String listingKind(Listing e) => kindOfType(e.type, seed: e.id);

// ═════════════════════════ Market tab ═════════════════════════

class MarketScreen extends ConsumerStatefulWidget {
  const MarketScreen({super.key});
  @override
  ConsumerState<MarketScreen> createState() => _MarketState();
}

class _MarketState extends ConsumerState<MarketScreen> {
  String type = 'all';
  String sort = 'new';
  String q = '';
  bool favOnly = false;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(listingsProvider);
    final favs = ref.watch(favoritesProvider);
    var list = [...(async.valueOrNull ?? const <Listing>[])];
    if (type != 'all') list = list.where((e) => e.type == type).toList();
    if (q.isNotEmpty) list = list.where((e) => e.title.toLowerCase().contains(q.toLowerCase())).toList();
    if (favOnly) list = list.where((e) => favs.contains(e.id)).toList();
    list.sort((a, b) => switch (sort) {
          'cheap' => a.priceAzn.compareTo(b.priceAzn),
          'exp' => b.priceAzn.compareTo(a.priceAzn),
          _ => a.vip != b.vip
              ? (a.vip ? -1 : 1)
              : (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
        });

    return YmPage(
      title: l.t('marketTitle'),
      actions: [YmBtn(l.t('addAd'), small: true, kind: YmBtnKind.accent, onTap: () => showListingForm(context))],
      onRefresh: () async => ref.invalidate(listingsProvider),
      header: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
          child: Row(children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => q = v.trim()),
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(hintText: l.t('searchModel')),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: sort,
                  borderRadius: BorderRadius.circular(12),
                  dropdownColor: p.surface,
                  style: TextStyle(fontSize: 15, color: p.ink, fontFamily: YmFonts.body),
                  items: [for (final s in ['new', 'cheap', 'exp']) DropdownMenuItem(value: s, child: Text(l.t('sort_$s')))],
                  onChanged: (v) => setState(() => sort = v ?? 'new'),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        YmChipBar(chips: [
          YmChip(label: l.t('all'), selected: type == 'all' && !favOnly, onTap: () => setState(() {
                type = 'all';
                favOnly = false;
              })),
          for (final t in listingTypes) YmChip(label: l.t('lt_$t'), selected: type == t, onTap: () => setState(() => type = t)),
          YmChip(label: '❤️ ${l.t('favorites')}', selected: favOnly, onTap: () => setState(() => favOnly = !favOnly)),
        ]),
      ]),
      children: [
        Text.rich(TextSpan(children: [
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('checkedPill'), kind: YmPillKind.chk)),
          TextSpan(text: '  ${l.t('checkedNote')}'),
        ]), style: TextStyle(fontSize: 13, color: p.muted)),
        YmLbl(l.t('adsCount').replaceAll('{n}', '${list.length}')),
        if (async.isLoading && !async.hasValue)
          const Row(children: [Expanded(child: YmSkeleton(height: 230)), SizedBox(width: 10), Expanded(child: YmSkeleton(height: 230))])
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(listingsProvider))
        else if (list.isEmpty)
          YmEmptyBox(l.t('noAds'))
        else
          for (var i = 0; i < list.length; i += 2)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: ListingCard(e: list[i])),
                const SizedBox(width: 10),
                Expanded(child: i + 1 < list.length ? ListingCard(e: list[i + 1]) : const SizedBox()),
              ]),
            ),
      ],
    );
  }
}

/// Demo `.lcard`.
class ListingCard extends ConsumerWidget {
  final Listing e;
  const ListingCard({super.key, required this.e});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final fav = ref.watch(favoritesProvider).contains(e.id);
    final mine = isMyListing(ref, e);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showListingSheet(context, e.id),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              e.photos.isNotEmpty
                  ? Image.network(e.photos.first, fit: BoxFit.cover, errorBuilder: (_, __, ___) => BikeArt(kind: listingKind(e), color: listingColor(e)))
                  : BikeArt(kind: listingKind(e), color: listingColor(e)),
              Positioned(
                left: 8,
                top: 8,
                child: Wrap(spacing: 4, children: [
                  if (e.vip) const YmStatusPill('VIP', kind: YmPillKind.vip),
                  if (mine) YmStatusPill(l.t('yours')),
                ]),
              ),
              if (e.inspected) Positioned(left: 8, bottom: 8, child: YmStatusPill(l.t('checkedPill'), kind: YmPillKind.chk)),
              Positioned(
                right: 6,
                top: 6,
                child: GestureDetector(
                  onTap: () => toggleFavorite(ref, e.id),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: p.surface, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 3))]),
                    alignment: Alignment.center,
                    child: Text(fav ? '❤️' : '🤍', style: const TextStyle(fontSize: 14)),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtPrice(e.priceAzn), style: ymDisplay(context, 20)),
              const SizedBox(height: 3),
              Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 3),
              Text(['${e.year}', '${fmtNum(e.mileage)} km', if ((e.cc ?? 0) > 0) '${e.cc} sm³'].join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
              Text('${e.city} · ${_daysAgo(l, e.createdAt)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

String _daysAgo(L10n l, DateTime? at) {
  if (at == null) return '';
  final d = DateTime.now().difference(at).inDays;
  return d <= 0 ? l.t('today') : l.f('daysAgo', {'n': '$d'});
}

// ═════════════════════════ Listing sheet ═════════════════════════

Future<void> showListingSheet(BuildContext context, String id) => showYmSheet(context, ListingSheet(id: id));

class ListingDetailScreen extends StatelessWidget {
  final String id;
  const ListingDetailScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context) => YmSheetPage(child: ListingSheet(id: id, asPage: true));
}

/// Demo `listingSheet()`.
class ListingSheet extends ConsumerWidget {
  final String id;
  final bool asPage;
  const ListingSheet({super.key, required this.id, this.asPage = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(listingsProvider);
    final e = async.valueOrNull?.where((x) => x.id == id).firstOrNull;
    if (e == null) {
      return YmSheetBody(children: [async.isLoading ? const Center(child: YmSpinner()) : Text(l.t('listingGone'), style: context.text.headlineSmall)]);
    }
    final mine = isMyListing(ref, e);
    final fav = ref.watch(favoritesProvider).contains(e.id);
    return YmSheetBody(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: e.photos.isEmpty
              ? BikeArt(kind: listingKind(e), color: listingColor(e), widthFactor: .8)
              : PageView(children: [for (final u in e.photos) Image.network(u, fit: BoxFit.cover)]),
        ),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (e.vip) const YmStatusPill('VIP', kind: YmPillKind.vip),
        if (e.inspected) YmStatusPill(l.t('masterChecked'), kind: YmPillKind.chk),
        YmTag(l.t('lt_${e.type}')),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(fmtPrice(e.priceAzn), style: ymDisplay(context, 34)),
        Text(e.title, style: context.text.headlineSmall),
      ]),
      YmKv([
        (l.t('yearMade'), '${e.year}'),
        (l.t('mileage'), '${fmtNum(e.mileage)} km'),
        (l.t('engine'), (e.cc ?? 0) > 0 ? '${e.cc} sm³' : l.t('electricEngine')),
        (l.t('color'), e.color != null && !e.color!.startsWith('#') ? e.color : null),
        (l.t('city'), e.city),
        (l.t('seller'), fmtPhone(e.phone)),
      ]),
      Text(e.desc?.isNotEmpty == true ? e.desc! : l.t('noDesc'), style: context.text.bodyLarge),
      if (e.inspected)
        YmCard(borderColor: p.ok, children: [
          Text(l.t('inspPassed'), style: TextStyle(fontWeight: FontWeight.w700, color: p.ok)),
          Text(l.t('inspPassedBody'), style: TextStyle(fontSize: 13, color: p.muted)),
        ])
      else if (!mine)
        YmCard(children: [
          Text(l.t('checkBefore'), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(l.t('checkBeforeBody'), style: TextStyle(fontSize: 13, color: p.muted)),
          Align(
            alignment: Alignment.centerLeft,
            child: YmBtn(l.t('orderInsp'), small: true, kind: YmBtnKind.accent, onTap: () {
              Navigator.of(context).maybePop();
              showYmSheet(context, InspectionSheet(listing: e));
            }),
          ),
        ]),
      if (mine)
        Row(children: [
          Expanded(child: YmBtn(l.t('edit'), block: true, onTap: () {
            Navigator.of(context).maybePop();
            showListingForm(context, id: e.id);
          })),
          const SizedBox(width: 8),
          YmBtn(l.t('delete'), kind: YmBtnKind.ghost, onTap: () async {
            final ok = await ymConfirm(context, title: l.t('deleteListing'), body: l.t('deleteListingBody'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
            if (!ok) return;
            await Repo.deleteListing(e.id);
            ref.invalidate(listingsProvider);
            if (context.mounted) Navigator.of(context).maybePop();
          }),
        ])
      else
        Row(children: [
          Expanded(child: YmBtn(l.t('call'), block: true, onTap: e.phone == null ? null : () => callPhone(e.phone))),
          const SizedBox(width: 8),
          YmBtn(fav ? l.t('faved') : l.t('addFav'), kind: YmBtnKind.ghost, onTap: () => toggleFavorite(ref, e.id)),
        ]),
      if (!mine)
        Center(
          child: TextButton(
            onPressed: () async {
              final r = await ymPrompt(context, title: l.t('reportListing'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
              if (r != null) {
                await Backend.report('listing', e.id, r);
                if (context.mounted) ymToast(context, l.t('reportSent'));
              }
            },
            child: Text(l.t('report'), style: TextStyle(color: p.muted, fontSize: 13)),
          ),
        ),
    ]);
  }
}

/// Demo `checkSheet()`: pick a mechanic, what is checked, price, order.
class InspectionSheet extends ConsumerStatefulWidget {
  final Listing listing;
  const InspectionSheet({super.key, required this.listing});
  @override
  ConsumerState<InspectionSheet> createState() => _InspectionState();
}

class _InspectionState extends ConsumerState<InspectionSheet> {
  String? pick;
  bool sending = false;
  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final masters = [...(ref.watch(mechanicsProvider).valueOrNull ?? const <MechanicInfo>[])]..sort((a, b) => b.rating.compareTo(a.rating));
    pick ??= masters.firstOrNull?.id;
    final x = widget.listing;
    return YmSheetBody(children: [
      Text(l.t('inspTitle'), style: context.text.headlineSmall),
      Text('${x.title} · ${x.city}', style: TextStyle(fontSize: 13, color: context.muted)),
      YmLbl(l.t('pickMaster')),
      if (masters.isEmpty) YmEmptyBox(l.t('noMechanics')),
      for (final m in masters.take(6))
        YmOpt(
          title: '${m.name} · ★ ${m.rating.toStringAsFixed(1)}',
          subtitle: [m.area, m.services.take(3).map(l.problemName).join(', ')].whereType<String>().join(' · '),
          selected: pick == m.id,
          onTap: () => setState(() => pick = m.id),
        ),
      YmLbl(l.t('whatChecked')),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final k in ['engine', 'chain', 'brake', 'elec', 'docs']) YmTag(l.t('chk_$k'))]),
      YmPriceBox(label: l.t('price'), value: '20 ₼'),
      YmBtn(l.t('orderBtn'), kind: YmBtnKind.accent, block: true, busy: sending, onTap: pick == null || sending
          ? null
          : () async {
              setState(() => sending = true);
              final m = masters.firstWhere((e) => e.id == pick);
              await Backend.report('inspection_request', x.id, 'Inspection for "${x.title}" by mechanic ${m.id} (${m.name})');
              if (!context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              Navigator.of(context).pop();
              messenger.showSnackBar(SnackBar(content: Text(l.f('inspOrdered', {'name': m.name}))));
            }),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.of(context).pop()),
    ]);
  }
}

// ═════════════════════════ My listings ═════════════════════════

class MyListingsScreen extends ConsumerWidget {
  const MyListingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(listingsProvider);
    ref.watch(_demoMine);
    final mine = (async.valueOrNull ?? const <Listing>[]).where((e) => isMyListing(ref, e)).toList();
    return YmScaffold(
      title: l.t('myListings'),
      actions: [IconButton(icon: const Icon(Icons.add_rounded), onPressed: () => showListingForm(context))],
      body: ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
        if (async.isLoading && !async.hasValue)
          const Center(child: YmSpinner())
        else if (mine.isEmpty)
          YmEmpty(l.t('noMyListings'), icon: Icons.sell_outlined, actionLabel: l.t('addAd'), onAction: () => showListingForm(context))
        else
          for (var i = 0; i < mine.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: ListingCard(e: mine[i])),
                  const SizedBox(width: 10),
                  Expanded(child: i + 1 < mine.length ? ListingCard(e: mine[i + 1]) : const SizedBox()),
                ]),
              ),
            ),
      ]),
    );
  }
}

// ═════════════════════════ Listing form ═════════════════════════

Future<void> showListingForm(BuildContext context, {String? id}) => showYmSheet(context, ListingForm(id: id));

class ListingEditScreen extends StatelessWidget {
  final String? id;
  const ListingEditScreen({super.key, this.id});
  @override
  Widget build(BuildContext context) => YmSheetPage(child: ListingForm(id: id, asPage: true));
}

/// Demo `addListing()`: type chips, make/model, year/km, cc/price, city,
/// color swatches, description, photos.
class ListingForm extends ConsumerStatefulWidget {
  final String? id;
  final bool asPage;
  const ListingForm({super.key, this.id, this.asPage = false});
  @override
  ConsumerState<ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends ConsumerState<ListingForm> {
  final title = TextEditingController();
  final year = TextEditingController();
  final km = TextEditingController();
  final cc = TextEditingController();
  final price = TextEditingController();
  final city = TextEditingController(text: 'Bakı');
  final desc = TextEditingController();
  String type = 'moto';
  String color = listingColors.first;
  List<String> photos = [];
  Listing? cur;
  bool loaded = false, saving = false, uploading = false;

  @override
  void dispose() {
    for (final c in [title, year, km, cc, price, city, desc]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(List<Listing> all) {
    if (loaded) return;
    loaded = true;
    if (widget.id == null) return;
    final e = cur = all.where((x) => x.id == widget.id).firstOrNull;
    if (e == null) return;
    title.text = e.title;
    year.text = '${e.year}';
    km.text = '${e.mileage}';
    cc.text = e.cc?.toString() ?? '';
    price.text = '${e.priceAzn}';
    city.text = e.city;
    desc.text = e.desc ?? '';
    type = e.type;
    color = hexOf(listingColor(e));
    photos = [...e.photos];
  }

  void _close() => widget.asPage ? (context.canPop() ? context.pop() : context.go('/market')) : Navigator.of(context).pop();

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    final pr = int.tryParse(price.text.replaceAll(RegExp(r'\D'), ''));
    if (title.text.trim().isEmpty) return ymToast(context, l.t('needTitle'));
    if (pr == null || pr <= 0) return ymToast(context, l.t('needPrice'));
    final y = int.tryParse(year.text) ?? DateTime.now().year;
    setState(() => saving = true);
    final isNew = cur == null;
    final listing = Listing(
      id: cur?.id ?? nid(),
      sellerId: myUid,
      title: title.text.trim(),
      city: city.text.trim().isEmpty ? 'Bakı' : city.text.trim(),
      priceAzn: pr,
      year: y,
      mileage: int.tryParse(km.text.replaceAll(RegExp(r'\D'), '')) ?? 0,
      cc: type == 'electro' ? 0 : int.tryParse(cc.text),
      type: type,
      color: color,
      phone: normalizePhone(ref.read(profilePhoneProvider)),
      desc: desc.text.trim(),
      photos: photos,
      vip: cur?.vip ?? false,
      inspected: cur?.inspected ?? false,
      createdAt: cur?.createdAt ?? DateTime.now(),
    );
    final ok = await Repo.saveListing(listing, isNew: isNew);
    if (!mounted) return;
    setState(() => saving = false);
    if (!ok) return ymToast(context, l.t('errGeneric'));
    if (!hasSupabase && isNew) ref.read(_demoMine.notifier).state = {...ref.read(_demoMine), listing.id};
    ref.invalidate(listingsProvider);
    final messenger = ScaffoldMessenger.of(context);
    _close();
    messenger.showSnackBar(SnackBar(content: Text(l.t(isNew ? 'adPosted' : 'saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(listingsProvider);
    if (widget.id != null && !async.hasValue) return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    _fill(async.valueOrNull ?? const []);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    Widget two(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
    return YmSheetBody(children: [
      Text(cur == null ? l.t('postAd') : l.t('edit'), style: context.text.headlineSmall),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('type')),
        const SizedBox(height: 6),
        YmSegmented<String>(value: type, onChanged: (v) => setState(() => type = v), options: [for (final t in listingTypes) (t, l.t('lt_$t'))]),
      ]),
      YmField(label: l.t('makeModel'), hint: l.t('makeModelHint'), ctrl: title, maxLength: 40),
      two(
        YmField(label: l.t('yearLbl'), hint: '2020', ctrl: year, keyboard: TextInputType.number, formatters: digits, maxLength: 4),
        YmField(label: l.t('kmLbl'), hint: '15000', ctrl: km, keyboard: TextInputType.number, formatters: digits, maxLength: 7),
      ),
      two(
        YmField(label: l.t('ccLbl'), hint: '500', ctrl: cc, keyboard: TextInputType.number, formatters: digits, maxLength: 5),
        YmField(label: l.t('priceLbl'), hint: '6500', ctrl: price, keyboard: TextInputType.number, formatters: digits, maxLength: 7),
      ),
      YmField(label: l.t('cityArea'), hint: 'Bakı', ctrl: city, maxLength: 40),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('color')),
        const SizedBox(height: 8),
        Row(children: [
          for (final c in listingColors)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => setState(() => color = c),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: colorOfHex(c),
                    shape: BoxShape.circle,
                    border: Border.all(color: color == c ? p.accent : Colors.black12, width: color == c ? 3 : 2),
                  ),
                ),
              ),
            ),
        ]),
      ]),
      YmField(label: l.t('description'), hint: l.t('descHint'), ctrl: desc, maxLines: 4, minLines: 2, maxLength: 300),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        YmLbl(l.t('photosLbl')),
        const SizedBox(height: 6),
        if (!hasSupabase)
          YmNote('${l.t('addPhotos')} — ${l.t('demoBadge')}')
        else
          SizedBox(
            height: 76,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final u in photos)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(u, width: 76, height: 76, fit: BoxFit.cover)),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: GestureDetector(
                        onTap: () => setState(() => photos.remove(u)),
                        child: const CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 12, color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
              if (photos.length < 8)
                GestureDetector(
                  onTap: uploading
                      ? null
                      : () async {
                          setState(() => uploading = true);
                          final urls = await pickAndUpload('listings', max: 8 - photos.length);
                          if (mounted) {
                            setState(() {
                              photos.addAll(urls);
                              uploading = false;
                            });
                          }
                        },
                  child: Container(
                    width: photos.isEmpty ? 180 : 76,
                    height: 76,
                    decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.line)),
                    alignment: Alignment.center,
                    child: uploading ? const YmSpinner() : Text(photos.isEmpty ? l.t('addPhotos') : '＋', style: TextStyle(color: p.muted, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
      ]),
      YmBtn(cur == null ? l.t('publishAd') : l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: _close),
    ]);
  }
}
