import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../core/art.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/engine.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/pickers.dart';
import '../core/play_billing.dart';
import '../core/prefs.dart';
import '../core/repo.dart';
import '../core/services.dart';
import '../core/social.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'billing.dart' show showPromoteListing;
import 'chat.dart' show ReportBlockMenu, confirmBlockUser, openChat;
import 'electro_garage.dart';
import 'moto_picker.dart';
import 'parts.dart' show PartsView;
import 'profile.dart' show PersonRow;

const listingTypes = ['moto', 'moped', 'scooter'];
const engineTypes = ['petrol', 'electric'];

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

/// "3" / "2.5" for decimal specs.
String fmtDec(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Short specs on the card: "⚡ 3 kW · 72 V 32 Ah · 70 km" or
/// "150 cc · Injector · 4T". Empty when the listing has no specs.
String listingSpecLine(L10n l, Listing e) {
  if (e.electric) {
    final battery = [
      if (e.batteryV != null) '${e.batteryV} ${l.t('u_v')}',
      if (e.batteryAh != null) '${e.batteryAh} ${l.t('u_ah')}',
    ].join(' ');
    final parts = [
      if (e.powerKw != null) '${fmtDec(e.powerKw!)} ${l.t('u_kw')}',
      if (battery.isNotEmpty) battery,
      if (e.rangeKm != null) '${e.rangeKm} ${l.t('u_km')}',
    ];
    return parts.isEmpty ? l.t('eng_electric') : '⚡ ${parts.join(' · ')}';
  }
  return [
    if ((e.cc ?? 0) > 0) '${e.cc} ${l.t('u_cc')}',
    if (e.fuelSystem != null) l.t('fs_${e.fuelSystem}'),
    if (e.strokes != null) '${e.strokes}${l.t('u_stroke')}',
  ].join(' · ');
}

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
  /// Opens on the Electro Garage shop (`/market?shop=1`).
  final bool shop;
  const MarketScreen({super.key, this.shop = false});
  @override
  ConsumerState<MarketScreen> createState() => _MarketState();
}

class _MarketState extends ConsumerState<MarketScreen> {
  String type = 'all';
  String engine = 'all';
  String sort = 'new';
  String q = '';
  bool favOnly = false;

  /// Make and model (null = all).
  String? brandF, modelF;

  /// Year, price and mileage limits, typed in the form.
  final yearFrom = TextEditingController(), yearTo = TextEditingController();
  final priceFrom = TextEditingController(), priceTo = TextEditingController();
  final kmTo = TextEditingController();
  String? city, cond;
  bool photoOnly = false;
  bool moreOpen = false;

  /// "Show N listings" scrolls here.
  final _results = GlobalKey();

  /// ads (riders' listings) | parts (mechanics) | shop (Electro Garage)
  late String tab = widget.shop ? 'shop' : 'ads';

  @override
  void dispose() {
    for (final c in [yearFrom, yearTo, priceFrom, priceTo, kmTo]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _num(TextEditingController c) {
    final v = int.tryParse(c.text.trim());
    return v == null || v <= 0 ? null : v;
  }

  bool get _filtered =>
      type != 'all' || engine != 'all' || favOnly || brandF != null || city != null || cond != null || photoOnly ||
      [yearFrom, yearTo, priceFrom, priceTo, kmTo].any((c) => c.text.trim().isNotEmpty);

  void _resetAll() => setState(() {
        type = 'all';
        engine = 'all';
        favOnly = false;
        brandF = modelF = city = cond = null;
        photoOnly = false;
        for (final c in [yearFrom, yearTo, priceFrom, priceTo, kmTo]) {
          c.clear();
        }
      });

  /// The current filter as a saved search (only what the server can match).
  SavedSearch _asSearch(L10n l) {
    final p2 = _num(priceTo);
    final label = [
      ?brandF,
      ?modelF,
      if (type != 'all') l.t('lt_$type'),
      if (engine != 'all') l.t('engT_$engine'),
      ?city,
      if (p2 != null) '≤ $p2 ₼',
    ].join(' · ');
    return SavedSearch(
      id: '',
      label: label.isEmpty ? l.t('ssAll') : label,
      type: type == 'all' ? null : type,
      engine: engine == 'all' ? null : engine,
      brand: brandF,
      model: modelF,
      city: city,
      priceMax: p2,
    );
  }

  Future<void> _saveSearch() async {
    final l = ref.read(l10nProvider);
    if (myUid == null) return;
    final s = _asSearch(l);
    try {
      await SavedSearchRepo.add(s);
      ref.invalidate(savedSearchesProvider);
      if (mounted) ymToast(context, l.f('ssSaved', {'label': s.label}));
    } catch (e) {
      if (mounted) ymToast(context, l.t(e.toString().contains('row-level') ? 'ssLimit' : errorCode(e)));
    }
  }

  Future<void> _pickBrandFilter(List<Listing> all) async {
    final counts = <String, int>{};
    for (final e in all) {
      if (e.brand != null) counts[e.brand!] = (counts[e.brand!] ?? 0) + 1;
    }
    // Every make in the catalog, with the number of listings next to it.
    final r = await pickMotoBrand(context, counts: counts, allowOther: false);
    if (r?.value == null || !mounted) return;
    setState(() {
      if (r!.value != brandF) modelF = null;
      brandF = r.value;
    });
  }

  Future<void> _pickModelFilter(List<Listing> all) async {
    if (brandF == null) return _pickBrandFilter(all);
    final counts = <String, int>{};
    for (final e in all) {
      if (e.brand == brandF && e.model != null) counts[e.model!] = (counts[e.model!] ?? 0) + 1;
    }
    final catalog = ref.read(motoCatalogProvider).valueOrNull ?? const <MotoBrand>[];
    final known = catalog.where((b) => b.name == brandF).firstOrNull;
    final models = {...?known?.models, ...counts.keys}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (models.isEmpty) return;
    final r = await pickMotoModel(context, MotoBrand(id: brandF!, name: brandF!, models: models),
        counts: counts, allowOther: false);
    if (r?.value == null || !mounted) return;
    setState(() => modelF = r!.value);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(listingsProvider);
    final favs = ref.watch(favoritesProvider);
    final everything = async.valueOrNull ?? const <Listing>[];

    var (y1, y2) = (_num(yearFrom), _num(yearTo));
    if (y1 != null && y2 != null && y1 > y2) (y1, y2) = (y2, y1);
    var (p1, p2) = (_num(priceFrom), _num(priceTo));
    if (p1 != null && p2 != null && p1 > p2) (p1, p2) = (p2, p1);
    final km = _num(kmTo);
    final needle = q.toLowerCase();

    // Everything but the type, so each type tile can show its own count.
    bool base(Listing e) =>
        (engine == 'all' || e.engine == engine) &&
        (brandF == null || e.brand == brandF) &&
        (modelF == null || e.model == modelF) &&
        (y1 == null || e.year >= y1) &&
        (y2 == null || e.year <= y2) &&
        (p1 == null || e.priceAzn >= p1) &&
        (p2 == null || e.priceAzn <= p2) &&
        (km == null || e.mileage <= km) &&
        (city == null || e.city == city) &&
        (cond == null || e.condition == cond) &&
        (!photoOnly || e.photos.isNotEmpty) &&
        (!favOnly || favs.contains(e.id)) &&
        (needle.isEmpty || '${e.title} ${e.brand ?? ''} ${e.model ?? ''}'.toLowerCase().contains(needle));
    final pool = everything.where(base).toList();
    final typeCount = <String, int>{};
    for (final e in pool) {
      typeCount[e.type] = (typeCount[e.type] ?? 0) + 1;
    }
    final list = type == 'all' ? pool : pool.where((e) => e.type == type).toList();
    list.sort((a, b) => switch (sort) {
          'cheap' => a.priceAzn.compareTo(b.priceAzn),
          'exp' => b.priceAzn.compareTo(a.priceAzn),
          // VIP on top, then boosted, then newest.
          _ => a.vip != b.vip
              ? (a.vip ? -1 : 1)
              : a.boosted != b.boosted
                  ? (a.boosted ? -1 : 1)
                  : b.sortAt.compareTo(a.sortAt),
        });
    final cities = everything.map((e) => e.city).where((c) => c.trim().isNotEmpty).toSet().toList()..sort();

    final bar = EgSegment(tab: tab, l: l, onChanged: (v) => setState(() => tab = v));
    if (tab == 'shop') return EgShopView(segment: bar);
    if (tab == 'parts') return PartsView(segment: bar);
    final segment = Padding(padding: const EdgeInsets.symmetric(horizontal: YmSpace.page), child: bar);

    final digits = [FilteringTextInputFormatter.digitsOnly];
    Widget numField(TextEditingController c, String hint, {int max = 7}) => TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: digits,
          maxLength: max,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(hintText: hint, counterText: ''),
        );
    Widget pair(String label, Widget a, Widget b) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(label),
          const SizedBox(height: 6),
          Row(children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]),
        ]);
    Widget select(String label, String? value, String allLabel, List<(String, String)> items, ValueChanged<String?> onChanged) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(label),
          const SizedBox(height: 6),
          DropdownButtonFormField<String?>(
            value: value,
            isExpanded: true,
            borderRadius: BorderRadius.circular(12),
            dropdownColor: p.surface,
            style: TextStyle(fontSize: 15, color: p.ink, fontFamily: YmFonts.body),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(allLabel)),
              for (final (v, t) in items) DropdownMenuItem<String?>(value: v, child: Text(t)),
            ],
            onChanged: onChanged,
          ),
        ]);

    final form = YmCard(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: MotoPickField(
            label: l.t('brandLbl'),
            value: brandF,
            placeholder: l.t('allBrands'),
            onTap: () => _pickBrandFilter(everything),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MotoPickField(
            label: l.t('modelLbl'),
            value: modelF,
            placeholder: l.t('allBrands'),
            onTap: () => _pickModelFilter(everything),
          ),
        ),
      ]),
      pair(l.t('yearMade'), numField(yearFrom, l.t('fromLbl'), max: 4), numField(yearTo, l.t('toLbl'), max: 4)),
      pair(l.t('priceLbl'), numField(priceFrom, l.t('fromLbl')), numField(priceTo, l.t('toLbl'))),
      InkWell(
        onTap: () => setState(() => moreOpen = !moreOpen),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(Icons.tune_rounded, size: 18, color: p.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(l.t('moreFiltersLbl'), style: TextStyle(fontSize: 14, color: p.muted))),
            Icon(moreOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: p.muted),
          ]),
        ),
      ),
      if (moreOpen) ...[
        select(l.t('city'), city, l.t('allCities'), [for (final c in cities) (c, c)], (v) => setState(() => city = v)),
        select(l.t('conditionLbl'), cond, l.t('anyCondition'), [('new', l.t('cond_new')), ('used', l.t('cond_used'))],
            (v) => setState(() => cond = v)),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(l.t('kmTo')),
          const SizedBox(height: 6),
          numField(kmTo, '∞'),
        ]),
        YmSwitchRow(title: l.t('withPhoto'), value: photoOnly, onChanged: (v) => setState(() => photoOnly = v)),
      ],
      Row(children: [
        if (_filtered) YmBtn(l.t('reset'), kind: YmBtnKind.ghost, onTap: _resetAll),
        if (_filtered) const SizedBox(width: 8),
        Expanded(
          child: YmBtn(l.t('showAds').replaceAll('{n}', '${list.length}'), block: true, kind: YmBtnKind.accent, onTap: () {
            FocusScope.of(context).unfocus();
            final c = _results.currentContext;
            if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
          }),
        ),
      ]),
      if (_filtered && hasSupabase)
        Center(
          child: TextButton.icon(
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: Text(l.t('ssSave')),
            onPressed: _saveSearch,
          ),
        ),
    ]);

    return YmPage(
      title: l.t('marketTitle'),
      actions: [YmBtn(l.t('addAd'), small: true, kind: YmBtnKind.accent, onTap: () => showListingForm(context))],
      onRefresh: () async => ref.invalidate(listingsProvider),
      header: Column(children: [
        segment,
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
          child: TextField(
            onChanged: (v) => setState(() => q = v.trim()),
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(hintText: l.t('searchModel'), prefixIcon: const Icon(Icons.search_rounded)),
          ),
        ),
      ]),
      children: [
        Row(children: [
          for (final (i, t) in listingTypes.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: YmBigTile(
                icon: typeIcon(t),
                label: l.t('lt_$t'),
                sub: l.t('adsCount').replaceAll('{n}', '${typeCount[t] ?? 0}'),
                selected: type == t,
                square: true,
                onTap: () => setState(() => type = type == t ? 'all' : t),
              ),
            ),
          ],
        ]),
        Row(children: [
          for (final (i, g) in engineTypes.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: YmBigTile(
                icon: g == 'electric' ? Icons.bolt_rounded : Icons.local_gas_station_rounded,
                label: l.t(g == 'electric' ? 'tileElectric' : 'tilePetrol'),
                selected: engine == g,
                onTap: () => setState(() => engine = engine == g ? 'all' : g),
              ),
            ),
          ],
        ]),
        form,
        Row(key: _results, children: [
          Expanded(child: YmLbl(l.t('adsCount').replaceAll('{n}', '${list.length}'))),
          if (hasSupabase)
            IconButton(
              tooltip: l.t('ssTitle'),
              onPressed: () => showYmSheet(context, const _SavedSearchesSheet()),
              icon: Icon(Icons.notifications_none_rounded, color: p.muted),
            ),
          IconButton(
            tooltip: l.t('favorites'),
            onPressed: () => setState(() => favOnly = !favOnly),
            icon: Icon(favOnly ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: favOnly ? p.sos : p.muted),
          ),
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
        Text.rich(TextSpan(children: [
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: YmStatusPill(l.t('checkedPill'), kind: YmPillKind.chk)),
          TextSpan(text: '  ${l.t('checkedNote')}'),
        ]), style: TextStyle(fontSize: 13, color: p.muted)),
      ],
    );
  }
}

IconData typeIcon(String t) => switch (t) { 'moped' => Icons.moped_rounded, 'scooter' => Icons.electric_scooter_rounded, _ => Icons.two_wheeler_rounded };

/// Year of manufacture limits (form + filter); next year's models are on sale.
const minListingYear = 1950;
int maxListingYear() => DateTime.now().year + 1;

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
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: e.vip ? p.accent : (e.boosted ? p.blue : p.line), width: e.vip || e.boosted ? 2 : 1)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showListingSheet(context, e.id),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(fit: StackFit.expand, children: [
              e.photos.isNotEmpty
                  ? YmNetImage(e.photos.first, fit: BoxFit.cover, errorBuilder: (_, __, ___) => BikeArt(kind: listingKind(e), color: listingColor(e)))
                  : BikeArt(kind: listingKind(e), color: listingColor(e)),
              Positioned(
                left: 8,
                top: 8,
                right: 42,
                child: Wrap(spacing: 4, runSpacing: 4, children: [
                  if (e.vip) const YmStatusPill('VIP', kind: YmPillKind.vip),
                  if (e.boosted && !e.vip) const YmStatusPill('⚡ BOOST', kind: YmPillKind.blue),
                  if (e.inspected) YmStatusPill(l.t('checkedPill'), kind: YmPillKind.chk),
                  if (mine) YmStatusPill(l.t('yours')),
                ]),
              ),
              Positioned(left: 0, right: 0, bottom: 0, child: PhotoCaption(fmtPrice(e.priceAzn), size: 21, icon: e.photos.length > 1 ? Icons.collections_rounded : null)),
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
              Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 3),
              Text('${e.year} · ${fmtNum(e.mileage)} ${l.t('u_km')}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.muted)),
              if (listingSpecLine(l, e).isNotEmpty)
                Text(listingSpecLine(l, e),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.ink)),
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
              : PhotoCarousel(urls: e.photos),
        ),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (e.vip) const YmStatusPill('VIP', kind: YmPillKind.vip),
        if (e.inspected) YmStatusPill(l.t('masterChecked'), kind: YmPillKind.chk),
        YmTag(l.t('lt_${e.type}')),
        YmTag(l.t('eng_${e.engine}')),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(fmtPrice(e.priceAzn), style: ymDisplay(context, 34)),
        Text(e.title, style: context.text.headlineSmall),
      ]),
      YmKv([
        (l.t('yearMade'), '${e.year}'),
        (l.t('mileage'), '${fmtNum(e.mileage)} ${l.t('u_km')}'),
        (l.t('engineType'), l.t('eng_${e.engine}')),
        ..._specRows(l, e),
        (l.t('color'), e.color != null && !e.color!.startsWith('#') ? e.color : null),
        (l.t('city'), e.city),
        (l.t('seller'), fmtPhone(e.phone)),
      ]),
      Text(e.desc?.isNotEmpty == true ? e.desc! : l.t('noDesc'), style: context.text.bodyLarge),
      if (!mine) PersonRow(e.sellerId),
      Row(children: [
        Expanded(
          child: Text(
            [
              '${l.t('listingNo')}${e.id.substring(0, e.id.length < 8 ? e.id.length : 8).toUpperCase()}',
              if (e.createdAt != null) '${l.t('postedOn')}: ${l.day(e.createdAt!)}',
            ].join(' · '),
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
        ),
        YmBtn(l.t('shareLbl'), small: true, kind: YmBtnKind.ghost, icon: Icons.ios_share_rounded,
            onTap: () => Share.share('${e.title} · ${fmtPrice(e.priceAzn)}\n${AppConfig.siteUrl}/elanlar/${e.id}')),
      ]),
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
      if (mine && ref.watch(paymentsVisibleProvider))
        YmCard(borderColor: e.vip ? p.accent : (e.boosted ? p.blue : null), children: [
          Text(
              e.vip
                  ? l.f('vipActiveUntil', {'date': l.day(e.vipUntil!)})
                  : e.boosted
                      ? l.f('boostActiveUntil', {'date': l.day(e.boostUntil!)})
                      : l.t('promoteHint'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(l.t('promoteHintSub'), style: TextStyle(fontSize: 13, color: p.muted)),
          Align(
            alignment: Alignment.centerLeft,
            child: YmBtn(l.t(e.vip || e.boosted ? 'promoteMore' : 'promote'), small: true, kind: YmBtnKind.accent, icon: Icons.bolt_rounded, onTap: () {
              Navigator.of(context).maybePop();
              showPromoteListing(context, e);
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
            final deleted = await Repo.deleteListing(e.id);
            if (!context.mounted) return;
            if (!deleted) return ymToast(context, l.t('errNetwork'));
            ref.invalidate(listingsProvider);
            Navigator.of(context).maybePop();
          }),
        ])
      else
        Row(children: [
          Expanded(
            child: YmBtn(l.t('writeSeller'), block: true, kind: YmBtnKind.accent,
                onTap: () => openChat(context, ref, 'listing', refId: e.id, title: e.title)),
          ),
          if (e.phone != null) ...[
            const SizedBox(width: 8),
            YmBtn(l.t('call'), onTap: () => callPhone(e.phone)),
          ],
          const SizedBox(width: 8),
          YmBtn(fav ? l.t('faved') : l.t('addFav'), kind: YmBtnKind.ghost, onTap: () => toggleFavorite(ref, e.id)),
        ]),
      _Comments(listing: e, mine: mine),
      ..._similar(context, l, e, async.valueOrNull ?? const <Listing>[]),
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
      if (!mine && e.sellerId != null)
        Center(
          child: TextButton(
            onPressed: () async {
              if (await confirmBlockUser(context, ref, e.sellerId!) && context.mounted) Navigator.of(context).maybePop();
            },
            child: Text(l.t('blockSeller'), style: TextStyle(color: p.muted, fontSize: 13)),
          ),
        ),
    ]);
  }
}

/// Up to 4 other listings: same make first, else the same kind of bike.
List<Widget> _similar(BuildContext context, L10n l, Listing e, List<Listing> all) {
  final others = all.where((x) => x.id != e.id && !x.blocked).toList()..sort((a, b) => b.sortAt.compareTo(a.sortAt));
  var pick = e.brand == null ? <Listing>[] : others.where((x) => x.brand == e.brand).take(4).toList();
  if (pick.isEmpty) pick = others.where((x) => x.type == e.type).take(4).toList();
  if (pick.isEmpty) return const [];
  return [
    YmLbl(l.t('similarAds')),
    for (var i = 0; i < pick.length; i += 2)
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: ListingCard(e: pick[i])),
          const SizedBox(width: 10),
          Expanded(child: i + 1 < pick.length ? ListingCard(e: pick[i + 1]) : const SizedBox()),
        ]),
      ),
  ];
}

/// Public questions under a listing. The seller (and admins) may remove any
/// comment, everyone their own.
class _Comments extends ConsumerStatefulWidget {
  final Listing listing;
  final bool mine;
  const _Comments({required this.listing, required this.mine});
  @override
  ConsumerState<_Comments> createState() => _CommentsState();
}

class _CommentsState extends ConsumerState<_Comments> {
  final input = TextEditingController();
  List<ListingComment>? list;
  bool failed = false, sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await Repo.listingComments(widget.listing.id);
      if (mounted) {
        setState(() {
          list = c;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _report(ListingComment c) async {
    final l = ref.read(l10nProvider);
    final r = await ymPrompt(context, title: l.t('report'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
    if (r == null) return;
    final ok = await Backend.report('listing_comment', '${widget.listing.id}/${c.id}', r);
    if (mounted) ymToast(context, l.t(ok ? 'reportSent' : 'errNetwork'));
  }

  Future<void> _block(ListingComment c) async {
    if (await confirmBlockUser(context, ref, c.authorId!, name: c.authorName) && mounted) await _load();
  }

  Future<void> _send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    final err = await Repo.addComment(widget.listing.id, text);
    if (!mounted) return;
    setState(() => sending = false);
    if (err != null) return ymToast(context, ref.read(l10nProvider).t(err));
    input.clear();
    FocusScope.of(context).unfocus();
    await _load();
  }

  Future<void> _delete(ListingComment c) async {
    final l = ref.read(l10nProvider);
    final ok = await ymConfirm(context,
        title: l.t('deleteComment'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!ok) return;
    final done = await Repo.deleteComment(widget.listing.id, c.id);
    if (!mounted) return;
    if (!done) return ymToast(context, l.t('errNetwork'));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final admin = ref.watch(sessionProvider).isAdmin;
    final items = list;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      YmLbl(items == null || items.isEmpty ? l.t('comments') : '${l.t('comments')} · ${items.length}'),
      const SizedBox(height: 6),
      if (items == null)
        failed
            ? TextButton(onPressed: _load, child: Text(l.t('retry')))
            : const Padding(padding: EdgeInsets.all(12), child: Center(child: YmSpinner()))
      else if (items.isEmpty)
        Text(l.t('noComments'), style: TextStyle(fontSize: 13, color: p.muted))
      else
        for (final c in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              YmAvatar(c.authorName ?? '?', radius: 15),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: c.authorName ?? '—', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    if (c.authorId != null && c.authorId == widget.listing.sellerId)
                      TextSpan(text: '  · ${l.t('seller')}', style: TextStyle(fontSize: 12, color: p.accent)),
                    TextSpan(text: '  ${l.ago(c.at)}', style: TextStyle(fontSize: 12, color: p.muted)),
                  ])),
                  const SizedBox(height: 2),
                  Text(c.text, style: const TextStyle(fontSize: 14.5, height: 1.3)),
                ]),
              ),
              if (widget.mine || admin || (c.authorId != null && c.authorId == myUid))
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l.t('delete'),
                  icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                  onPressed: () => _delete(c),
                )
              else
                ReportBlockMenu(
                  color: p.muted,
                  onReport: () => _report(c),
                  onBlock: c.authorId == null ? null : () => _block(c),
                ),
            ]),
          ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            controller: input,
            minLines: 1,
            maxLines: 4,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: l.t('listingCommentHint'), counterText: ''),
          ),
        ),
        IconButton(
          onPressed: sending ? null : _send,
          tooltip: l.t('send'),
          icon: sending ? const YmSpinner() : Icon(Icons.send_rounded, color: p.accent),
        ),
      ]),
    ]);
  }
}

/// Spec rows of the listing sheet (empty values are hidden by [YmKv]).
List<(String, String?)> _specRows(L10n l, Listing e) {
  String? yesNo(bool? v) => v == null ? null : l.t(v ? 'yes' : 'no');
  String? unit(num? v, String u) => v == null ? null : '${v is double ? fmtDec(v) : v} ${l.t(u)}';
  final both = <(String, String?)>[
    (l.t('conditionLbl'), e.condition == null ? null : l.t('cond_${e.condition}')),
    (l.t('accidentLbl'), yesNo(e.accident)),
    (l.t('registeredLbl'), e.registered == null ? null : l.t(e.registered! ? 'reg_yes' : 'reg_no')),
  ];
  if (e.electric) {
    final battery = [
      unit(e.batteryV, 'u_v'),
      unit(e.batteryAh, 'u_ah'),
      if (e.batteryType != null) l.t('bt_${e.batteryType}'),
    ].whereType<String>().join(' · ');
    return [
      (l.t('sp_power'), unit(e.powerKw, 'u_kw')),
      (l.t('batteryLbl'), battery),
      (l.t('sp_range'), unit(e.rangeKm, 'u_km')),
      (l.t('sp_charge'), unit(e.chargeHours, 'u_h')),
      (l.t('chargerLbl'), yesNo(e.chargerIncluded)),
      ...both,
    ];
  }
  return [
    (l.t('sp_cc'), unit(e.cc, 'u_cc')),
    (l.t('fuelSystemLbl'), e.fuelSystem == null ? null : l.t('fs_${e.fuelSystem}')),
    (l.t('strokesLbl'), e.strokes == null ? null : l.t('stroke_${e.strokes}')),
    (l.t('gearboxLbl'), e.gearbox == null ? null : l.t('gb_${e.gearbox}')),
    (l.t('sp_power'), unit(e.powerHp, 'u_hp')),
    ...both,
  ];
}

/// Swipeable listing photos with page dots; tap opens full screen.
/// Swipeable photos; a tap opens the full-screen viewer.
class PhotoCarousel extends StatefulWidget {
  final List<String> urls;
  const PhotoCarousel({super.key, required this.urls});
  @override
  State<PhotoCarousel> createState() => _CarouselState();
}

class _CarouselState extends State<PhotoCarousel> {
  int page = 0;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        PageView.builder(
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (_, i) => GestureDetector(
            onTap: () => showPhotoViewer(context, widget.urls, initial: i),
            child: YmNetImage(widget.urls[i], fit: BoxFit.cover,
                placeholder: const Center(child: YmSpinner()),
                errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined))),
          ),
        ),
        if (widget.urls.length > 1)
          Positioned(left: 0, right: 0, bottom: 10, child: Center(child: YmPageDots(count: widget.urls.length, index: page))),
      ]);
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
          subtitle: [m.area, servedEngines(m.services).map((e) => l.t('eng_$e')).join(' ')].whereType<String>().join(' · '),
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
  late final phone = TextEditingController(text: localPhone(ref.read(profilePhoneProvider)));
  // Electric.
  final powerKw = TextEditingController();
  final volts = TextEditingController();
  final amps = TextEditingController();
  final range = TextEditingController();
  final chargeH = TextEditingController();
  String? batteryType;
  bool? charger;
  // Petrol.
  final powerHp = TextEditingController();
  String? fuelSystem, gearbox;
  int? strokes;
  // Both.
  String? condition;
  bool? accident, registered;
  String type = 'moto';
  String engine = 'petrol';
  String color = listingColors.first;
  List<String> photos = [];
  // Make and model from the catalog; "other" = typed by hand.
  String? brand, model;
  bool otherBrand = false, otherModel = false;
  final modelText = TextEditingController();
  Listing? cur;
  bool loaded = false, saving = false;

  @override
  void dispose() {
    for (final c in [title, year, km, cc, price, city, desc, phone, powerKw, volts, amps, range, chargeH, powerHp, modelText]) {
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
    brand = e.brand;
    model = e.model;
    // Listings from before the catalog keep their free-text title.
    otherBrand = e.brand == null;
    year.text = '${e.year}';
    km.text = '${e.mileage}';
    cc.text = e.cc?.toString() ?? '';
    price.text = '${e.priceAzn}';
    city.text = e.city;
    desc.text = e.desc ?? '';
    type = e.type;
    engine = e.engine;
    String n(num? v) => v == null ? '' : (v is double ? fmtDec(v) : '$v');
    powerKw.text = n(e.powerKw);
    volts.text = n(e.batteryV);
    amps.text = n(e.batteryAh);
    range.text = n(e.rangeKm);
    chargeH.text = n(e.chargeHours);
    powerHp.text = n(e.powerHp);
    batteryType = e.batteryType;
    charger = e.chargerIncluded;
    fuelSystem = e.fuelSystem;
    gearbox = e.gearbox;
    strokes = e.strokes;
    condition = e.condition;
    accident = e.accident;
    registered = e.registered;
    color = hexOf(listingColor(e));
    photos = [...e.photos];
    if (e.phone != null) phone.text = localPhone(e.phone);
  }

  void _close() => widget.asPage ? (context.canPop() ? context.pop() : context.go('/market')) : Navigator.of(context).pop();

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    final pr = int.tryParse(price.text.replaceAll(RegExp(r'\D'), ''));
    String? b, m;
    String t;
    if (otherBrand) {
      t = title.text.trim();
      if (t.isEmpty) return ymToast(context, l.t('needTitle'));
    } else {
      if (brand == null) return ymToast(context, l.t('needBrand'));
      m = (otherModel ? modelText.text : model ?? '').trim();
      if (m.isEmpty) return ymToast(context, l.t('needModel'));
      b = brand;
      t = '$b $m';
    }
    if (pr == null || pr <= 0) return ymToast(context, l.t('needPrice'));
    final y = int.tryParse(year.text);
    if (y == null || y < minListingYear || y > maxListingYear()) return ymToast(context, l.t('errYear'));
    if (!isValidPhone(phone.text)) return ymToast(context, l.t('errPhone'));
    final missing = _missingSpec(l);
    if (missing != null) return ymToast(context, l.f('needField', {'f': missing}));
    setState(() => saving = true);
    final electric = engine == 'electric';
    final isNew = cur == null;
    final listing = Listing(
      id: cur?.id ?? nid(),
      sellerId: myUid,
      title: t,
      brand: b,
      model: m,
      city: city.text.trim().isEmpty ? 'Bakı' : city.text.trim(),
      priceAzn: pr,
      year: y,
      mileage: int.tryParse(km.text.replaceAll(RegExp(r'\D'), '')) ?? 0,
      type: type,
      engine: engine,
      powerKw: electric ? _dec(powerKw.text) : null,
      batteryV: electric ? int.tryParse(volts.text) : null,
      batteryAh: electric ? int.tryParse(amps.text) : null,
      batteryType: electric ? batteryType : null,
      rangeKm: electric ? int.tryParse(range.text) : null,
      chargeHours: electric ? _dec(chargeH.text) : null,
      chargerIncluded: electric ? charger : null,
      cc: electric ? null : int.tryParse(cc.text),
      fuelSystem: electric ? null : fuelSystem,
      strokes: electric ? null : strokes,
      gearbox: electric ? null : gearbox,
      powerHp: electric ? null : int.tryParse(powerHp.text),
      condition: condition,
      accident: accident,
      registered: registered,
      color: color,
      phone: normalizePhone(phone.text),
      desc: desc.text.trim(),
      photos: photos,
      vipUntil: cur?.vipUntil,
      boostUntil: cur?.boostUntil,
      bumpedAt: cur?.bumpedAt,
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
    final root = Navigator.of(context, rootNavigator: true).context;
    _close();
    messenger.showSnackBar(SnackBar(
      content: Text(l.t(isNew ? 'adPosted' : 'saved')),
      // A fresh listing is the best moment to offer VIP.
      action: isNew && PlayBilling.enabled && ref.read(paymentsVisibleProvider)
          ? SnackBarAction(label: l.t('promote'), onPressed: () {
              if (root.mounted) showPromoteListing(root, listing);
            })
          : null,
    ));
  }

  Future<void> _pickBrand() async {
    final r = await pickMotoBrand(context);
    if (r == null || !mounted) return;
    setState(() {
      if (r.other) {
        otherBrand = true;
        brand = model = null;
        return;
      }
      otherBrand = false;
      if (r.value != brand) {
        brand = r.value;
        model = null;
        otherModel = false;
        modelText.clear();
      }
    });
  }

  Future<void> _pickModel() async {
    final catalog = ref.read(motoCatalogProvider).valueOrNull ?? const <MotoBrand>[];
    final b = catalog.where((x) => x.name == brand).firstOrNull;
    // A make with no models listed: type the model.
    final r = b == null || b.models.isEmpty ? const MotoPick.other() : await pickMotoModel(context, b);
    if (r == null || !mounted) return;
    setState(() {
      otherModel = r.other;
      if (!r.other) model = r.value;
    });
  }

  static double? _dec(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  /// Label of the first empty required spec of the chosen engine.
  String? _missingSpec(L10n l) {
    bool pos(num? v) => v != null && v > 0;
    if (engine == 'electric') {
      if (!pos(_dec(powerKw.text))) return l.t('powerKwLbl');
      if (!pos(int.tryParse(volts.text))) return l.t('voltageLbl');
      if (!pos(int.tryParse(amps.text))) return l.t('capacityLbl');
      if (batteryType == null) return l.t('batteryTypeLbl');
      if (!pos(int.tryParse(range.text))) return l.t('rangeLbl');
      return null;
    }
    if (!pos(int.tryParse(cc.text))) return l.t('ccLbl');
    if (fuelSystem == null) return l.t('fuelSystemLbl');
    if (strokes == null) return l.t('strokesLbl');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(listingsProvider);
    ref.watch(motoCatalogProvider); // warm up for the make/model pickers
    if (widget.id != null && !async.hasValue) return const Padding(padding: EdgeInsets.all(40), child: Center(child: YmSpinner()));
    _fill(async.valueOrNull ?? const []);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final decimal = [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}([.,]\d?)?'))];
    const decKb = TextInputType.numberWithOptions(decimal: true);
    Widget two(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);
    Widget choice<T>(String label, T value, List<(T, String)> options, ValueChanged<T> onChanged) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          YmLbl(label),
          const SizedBox(height: 6),
          YmSegmented<T>(value: value, onChanged: (v) => setState(() => onChanged(v)), options: options),
        ]);
    final yesNo = [(true, l.t('yes')), (false, l.t('no'))];
    final electric = engine == 'electric';
    return YmSheetBody(children: [
      Text(cur == null ? l.t('postAd') : l.t('edit'), style: context.text.headlineSmall),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('type')),
        const SizedBox(height: 6),
        Row(children: [
          for (final (i, t) in listingTypes.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 92,
                child: YmBigTile(
                  square: true,
                  icon: typeIcon(t),
                  label: l.t('lt_$t'),
                  selected: type == t,
                  onTap: () => setState(() => type = t),
                ),
              ),
            ),
          ],
        ]),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl('${l.t('engineType')} *'),
        const SizedBox(height: 6),
        Row(children: [
          for (final (i, g) in engineTypes.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: YmBigTile(
                icon: g == 'electric' ? Icons.bolt_rounded : Icons.local_gas_station_rounded,
                label: l.t(g == 'electric' ? 'tileElectric' : 'tilePetrol'),
                height: 54,
                selected: engine == g,
                onTap: () => setState(() => engine = g),
              ),
            ),
          ],
        ]),
      ]),
      MotoPickField(
        label: '${l.t('brandLbl')} *',
        value: otherBrand ? l.t('otherBrand') : brand,
        placeholder: l.t('pickBrand'),
        onTap: _pickBrand,
      ),
      if (otherBrand)
        YmField(label: '${l.t('makeModel')} *', hint: l.t('makeModelHint'), ctrl: title, maxLength: 40)
      else if (brand != null && otherModel)
        YmField(label: '${l.t('modelLbl')} *', hint: l.t('modelHint'), ctrl: modelText, maxLength: 40, autofocus: true)
      else if (brand != null)
        MotoPickField(label: '${l.t('modelLbl')} *', value: model, placeholder: l.t('pickModel'), onTap: _pickModel),
      two(
        YmField(label: l.t('yearLbl'), hint: '2020', ctrl: year, keyboard: TextInputType.number, formatters: digits, maxLength: 4),
        YmField(label: l.t('kmLbl'), hint: '15000', ctrl: km, keyboard: TextInputType.number, formatters: digits, maxLength: 7),
      ),
      if (electric) ...[
        two(
          YmField(label: '${l.t('powerKwLbl')} *', hint: '3', ctrl: powerKw, keyboard: decKb, formatters: decimal),
          YmField(label: '${l.t('rangeLbl')} *', hint: '70', ctrl: range, keyboard: TextInputType.number, formatters: digits, maxLength: 4),
        ),
        two(
          YmField(label: '${l.t('voltageLbl')} *', hint: '72', ctrl: volts, keyboard: TextInputType.number, formatters: digits, maxLength: 3),
          YmField(label: '${l.t('capacityLbl')} *', hint: '32', ctrl: amps, keyboard: TextInputType.number, formatters: digits, maxLength: 3),
        ),
        choice<String?>('${l.t('batteryTypeLbl')} *', batteryType,
            [for (final b in ['lithium', 'lifepo4', 'gel']) (b, l.t('bt_$b'))], (v) => batteryType = v),
        YmField(label: l.t('chargeHoursLbl'), hint: '6', ctrl: chargeH, keyboard: decKb, formatters: decimal),
        choice<bool?>(l.t('chargerLbl'), charger, yesNo, (v) => charger = v),
      ] else ...[
        two(
          YmField(label: '${l.t('ccLbl')} *', hint: '150', ctrl: cc, keyboard: TextInputType.number, formatters: digits, maxLength: 4),
          YmField(label: l.t('powerHpLbl'), hint: '12', ctrl: powerHp, keyboard: TextInputType.number, formatters: digits, maxLength: 3),
        ),
        choice<String?>('${l.t('fuelSystemLbl')} *', fuelSystem,
            [for (final f in ['carb', 'injector']) (f, l.t('fs_$f'))], (v) => fuelSystem = v),
        choice<int?>('${l.t('strokesLbl')} *', strokes, [for (final n in [2, 4]) (n, l.t('stroke_$n'))], (v) => strokes = v),
        choice<String?>(l.t('gearboxLbl'), gearbox,
            [for (final g in ['manual', 'cvt', 'semi']) (g, l.t('gb_$g'))], (v) => gearbox = v),
      ],
      choice<String?>(l.t('conditionLbl'), condition, [for (final c in ['new', 'used']) (c, l.t('cond_$c'))], (v) => condition = v),
      choice<bool?>(l.t('accidentLbl'), accident, yesNo, (v) => accident = v),
      choice<bool?>(l.t('registeredLbl'), registered, [(true, l.t('reg_yes')), (false, l.t('reg_no'))], (v) => registered = v),
      YmField(label: l.t('priceLbl'), hint: '6500', ctrl: price, keyboard: TextInputType.number, formatters: digits, maxLength: 7),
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
        YmPhotoStrip(bucket: 'listings', photos: photos, onChanged: (v) => setState(() => photos = v)),
      ]),
      YmPhoneField(label: l.t('sellerPhone'), ctrl: phone),
      Text(l.t('requiredNote'), style: TextStyle(fontSize: 12, color: p.muted)),
      YmBtn(cur == null ? l.t('publishAd') : l.t('save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: _close),
    ]);
  }
}

/// Saved searches: what the rider gets a push about.
class _SavedSearchesSheet extends ConsumerWidget {
  const _SavedSearchesSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(savedSearchesProvider);
    final items = async.valueOrNull ?? const <SavedSearch>[];
    return YmSheetBody(children: [
      Text(l.t('ssTitle'), style: context.text.headlineSmall),
      Text(l.t('ssInfo'), style: TextStyle(color: context.muted, height: 1.4)),
      if (async.isLoading && !async.hasValue) const Center(child: YmSpinner()),
      if (async.hasValue && items.isEmpty) YmNotice(l.t('ssNone'), tone: YmTone.info, icon: Icons.info_outline_rounded),
      if (items.isNotEmpty)
        YmSection(children: [
          for (final s in items)
            YmRow(
              icon: Icons.notifications_active_outlined,
              title: s.label,
              trailing: IconButton(
                tooltip: l.t('delete'),
                icon: Icon(Icons.delete_outline_rounded, color: context.muted),
                onPressed: () async {
                  await SavedSearchRepo.remove(s.id);
                  ref.invalidate(savedSearchesProvider);
                },
              ),
            ),
        ]),
    ]);
  }
}
