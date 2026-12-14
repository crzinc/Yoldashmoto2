import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/l10n.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'marketplace.dart' show fmtPrice;

// ═════════════════════════ Electro Garage ═════════════════════════
//
// The official shop section of the Market tab. YoldashMoto is an
// ElectroGarage project. Products, prices and contacts are taken from
// electrogarage.az; payment never goes through the app — the buyer writes
// on WhatsApp or calls.

/// Contacts as on electrogarage.az.
class EgContacts {
  static const phone = '+994997666676';
  static const whatsapp = '994997666676';
  static const instagram = 'https://www.instagram.com/electroqaraj/';
  static const site = 'https://electrogarage.az/motosikletler-ve-skuterler';
}

/// Brand green of the section (light / dark theme).
Color egColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2ED3A0) : const Color(0xFF12B886);

const egLogo = 'assets/eg/logo.png';

/// One spec row: l10n key of the label and a value built for the language.
typedef EgSpec = (String, String Function(L10n));

class EgProduct {
  final String id, brand, name;
  final int price;
  final List<String> images;

  /// Card / sheet highlights.
  final int speedKmh, rangeKm;
  final int? range2Km;
  final double powerKw;
  final List<EgSpec> specs;
  const EgProduct({
    required this.id,
    required this.brand,
    required this.name,
    required this.price,
    required this.images,
    required this.speedKmh,
    required this.rangeKm,
    this.range2Km,
    required this.powerKw,
    required this.specs,
  });

  String get title => '$brand $name';
}

String _kmh(L10n l, int v) => '$v ${l.t('u_kmh')}';
String _range(L10n l, int one, int? two) => two == null
    ? '$one ${l.t('u_km')}'
    : l.f('egRange2', {'one': '$one', 'two': '$two'});

List<EgSpec> _specs({
  required int speed,
  required int range,
  int? range2,
  required int watts,
  required String battery,
  required bool removable,
  required String chargeKey,
  required int chargeH,
  required int kg,
  bool usb = false,
  bool reverse = false,
  required String per100,
}) =>
    [
      ('egS_type', (l) => l.t('egType_e')),
      ('egS_speed', (l) => _kmh(l, speed)),
      ('egS_range', (l) => _range(l, range, range2)),
      ('egS_power', (l) => '$watts ${l.t('u_w')}'),
      ('egS_motor', (_) => 'Bosch'),
      ('egS_battery', (l) => removable ? '$battery, ${l.t('egRemovable')}' : battery),
      (chargeKey, (l) => l.f('egHours', {'n': '$chargeH'})),
      ('egS_weight', (l) => '$kg ${l.t('u_kg')}'),
      if (usb) ('egS_usb', (l) => l.t('yes')),
      if (reverse) ('egS_reverse', (l) => l.t('yes')),
      ('egS_front', (l) => l.t('egFrontFork')),
      ('egS_rear', (_) => 'Monoshock'),
      ('egS_brakes', (_) => 'CBS'),
      ('egS_per100', (l) => l.f('egQapik', {'n': per100})),
    ];

/// Electric motorcycles on electrogarage.az (prices in AZN as on the site).
final egProducts = <EgProduct>[
  EgProduct(
    id: 'tc-max',
    brand: 'Super Soco',
    name: 'TC MAX',
    price: 7500,
    images: const ['assets/eg/tcmax_1.jpg', 'assets/eg/tcmax_2.jpg', 'assets/eg/tcmax_3.jpg', 'assets/eg/tcmax_4.jpg'],
    speedKmh: 110,
    rangeKm: 140,
    powerKw: 5.1,
    specs: _specs(
        speed: 110, range: 140, watts: 5100, battery: 'LiFePO4', removable: false, chargeKey: 'egS_charge', chargeH: 8, kg: 110, per100: '26'),
  ),
  EgProduct(
    id: 'tc-wanderer',
    brand: 'Super Soco',
    name: 'TC Wanderer',
    price: 6500,
    images: const ['assets/eg/wanderer_1.jpg', 'assets/eg/wanderer_2.jpg', 'assets/eg/wanderer_3.jpg', 'assets/eg/wanderer_4.jpg'],
    speedKmh: 80,
    rangeKm: 110,
    range2Km: 220,
    powerKw: 2.5,
    specs: _specs(
        speed: 80,
        range: 110,
        range2: 220,
        watts: 2500,
        battery: 'LiFePO4',
        removable: true,
        chargeKey: 'egS_fastCharge',
        chargeH: 3,
        kg: 120,
        usb: true,
        per100: '15'),
  ),
  EgProduct(
    id: 'ts-street-hunter',
    brand: 'Super Soco',
    name: 'TS Street Hunter',
    price: 6500,
    images: const ['assets/eg/hunter_1.jpg', 'assets/eg/hunter_2.jpg', 'assets/eg/hunter_3.jpg', 'assets/eg/hunter_4.jpg'],
    speedKmh: 80,
    rangeKm: 110,
    range2Km: 220,
    powerKw: 2.5,
    specs: _specs(
        speed: 80,
        range: 110,
        range2: 220,
        watts: 2500,
        battery: 'LiFePO4',
        removable: true,
        chargeKey: 'egS_fastCharge',
        chargeH: 3,
        kg: 120,
        usb: true,
        per100: '15'),
  ),
  EgProduct(
    id: 'tc',
    brand: 'Super Soco',
    name: 'TC',
    price: 3900,
    images: const ['assets/eg/tc_1.jpg', 'assets/eg/tc_2.jpg', 'assets/eg/tc_3.jpg', 'assets/eg/tc_4.jpg'],
    speedKmh: 50,
    rangeKm: 140,
    range2Km: 280,
    powerKw: 2.5,
    specs: _specs(
        speed: 50,
        range: 140,
        range2: 280,
        watts: 2500,
        battery: 'Li-ion 72V',
        removable: true,
        chargeKey: 'egS_charge',
        chargeH: 2,
        kg: 70,
        per100: '15'),
  ),
  EgProduct(
    id: 'tsx',
    brand: 'Super Soco',
    name: 'TSx',
    price: 3900,
    images: const ['assets/eg/tsx_1.jpg', 'assets/eg/tsx_2.jpg', 'assets/eg/tsx_3.jpg', 'assets/eg/tsx_4.jpg'],
    speedKmh: 50,
    rangeKm: 140,
    range2Km: 280,
    powerKw: 2.5,
    specs: _specs(
        speed: 50,
        range: 140,
        range2: 280,
        watts: 2500,
        battery: 'Li-ion 72V',
        removable: true,
        chargeKey: 'egS_charge',
        chargeH: 2,
        kg: 65,
        reverse: true,
        per100: '15'),
  ),
];

/// Products in the chosen order: 'pop' (shop's order), 'cheap', 'exp'.
List<EgProduct> sortedEgProducts(String sort) {
  final list = [...egProducts];
  if (sort == 'cheap') list.sort((a, b) => a.price.compareTo(b.price));
  if (sort == 'exp') list.sort((a, b) => b.price.compareTo(a.price));
  return list;
}

/// wa.me link with a ready message (about one product or the shop).
Uri egWhatsAppUri(L10n l, [EgProduct? p]) {
  final text = p == null ? l.t('egWaShop') : l.f('egWaProduct', {'name': p.title, 'price': fmtPrice(p.price)});
  return Uri.parse('https://wa.me/${EgContacts.whatsapp}?text=${Uri.encodeComponent(text)}');
}

Future<void> _open(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);

/// Logo on a white tile (the logo is drawn for a light background).
class EgLogo extends StatelessWidget {
  final double width, height;
  const EgLogo({super.key, this.width = 52, this.height = 52});
  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.ym.line),
        ),
        child: Image.asset(egLogo, fit: BoxFit.contain, semanticLabel: 'ElectroGarage'),
      );
}

/// "Ads | ● Electro Garage" switch at the top of the Market tab.
class EgSegment extends StatelessWidget {
  final bool shop;
  final ValueChanged<bool> onChanged;
  final L10n l;
  const EgSegment({super.key, required this.shop, required this.onChanged, required this.l});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    Widget btn(bool v, Widget child) => Expanded(
          child: Semantics(
            selected: shop == v,
            button: true,
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: shop == v ? p.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: shop == v ? const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))] : null,
                ),
                alignment: Alignment.center,
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: shop == v ? p.ink : p.muted),
                  child: child,
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
      child: Row(children: [
        btn(false, Text(l.t('egSegAds'))),
        btn(
          true,
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: egColor(context), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            const Text('Electro Garage'),
          ]),
        ),
      ]),
    );
  }
}

/// Body of the Electro Garage section (children of the Market page).
List<Widget> egSection(BuildContext context, L10n l, {required String sort, required ValueChanged<String> onSort}) {
  final p = context.ym;
  final list = sortedEgProducts(sort);
  return [
    // ── Shop head ──
    Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
      child: Row(children: [
        const EgLogo(width: 92, height: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Electro Garage', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            _EgBadge('✓ ${l.t('egOfficial')}'),
            const SizedBox(height: 4),
            Text('Super Soco · Vmoto', style: TextStyle(fontSize: 13, color: p.muted)),
          ]),
        ),
      ]),
    ),

    // ── Hero ──
    ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/eg/tc_4.jpg', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.3, 1],
                colors: [Colors.transparent, Color(0xC0000000)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('egHeroTitle'), style: ymDisplay(context, 24, color: Colors.white)),
              const SizedBox(height: 2),
              Text(l.t('egHeroSub'), style: const TextStyle(fontSize: 13.5, color: Color(0xE6FFFFFF))),
            ]),
          ),
        ]),
      ),
    ),

    // ── Perks ──
    Row(children: [
      for (final (i, k) in [('🛠️', 'egPerkService'), ('🔩', 'egPerkParts'), ('🏍️', 'egPerkTest')].indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
            child: Column(children: [
              Text(k.$1, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 2),
              Text(l.t(k.$2),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.muted)),
            ]),
          ),
        ),
      ],
    ]),

    // ── Count + sort ──
    Row(children: [
      Expanded(child: Text(l.f('egCount', {'n': '${list.length}'}), style: TextStyle(fontSize: 13, color: p.muted))),
      Wrap(spacing: 6, children: [
        for (final s in ['pop', 'cheap', 'exp'])
          YmChip(label: l.t(s == 'pop' ? 'egSortPop' : 'sort_$s'), selected: sort == s, onTap: () => onSort(s)),
      ]),
    ]),

    // ── Products ──
    for (var i = 0; i < list.length; i += 2)
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: EgProductCard(p: list[i])),
          const SizedBox(width: 10),
          Expanded(child: i + 1 < list.length ? EgProductCard(p: list[i + 1]) : const SizedBox()),
        ]),
      ),

    // ── Contact ──
    Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.t('egQuestions'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(l.t('egQuestionsBody'), style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _WaBtn(label: 'WhatsApp', onTap: () => _open(egWhatsAppUri(l)))),
          const SizedBox(width: 8),
          Expanded(child: YmBtn('📞 ${l.t('egCall')}', kind: YmBtnKind.ghost, block: true, onTap: () => callPhone(EgContacts.phone))),
        ]),
        const SizedBox(height: 8),
        YmBtn('Instagram: @electroqaraj', kind: YmBtnKind.ghost, block: true, onTap: () => _open(Uri.parse(EgContacts.instagram))),
        const SizedBox(height: 10),
        Text('📍 ${l.t('egAddress')}', style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
        const SizedBox(height: 4),
        Text('🚚 ${l.t('egDelivery')}', style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
      ]),
    ),
    YmNote(l.t('egSourceNote')),
  ];
}

class _EgBadge extends StatelessWidget {
  final String text;
  const _EgBadge(this.text);
  @override
  Widget build(BuildContext context) {
    final eg = egColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: eg.withValues(alpha: .16), borderRadius: BorderRadius.circular(6)),
      child: Text(text,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .4, color: eg)),
    );
  }
}

class _WaBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _WaBtn({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF1FA855),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Center(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white))),
          ),
        ),
      );
}

/// Product card in the 2-column grid.
class EgProductCard extends ConsumerWidget {
  final EgProduct p;
  const EgProductCard({super.key, required this.p});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final c = context.ym;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showEgProduct(context, p),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(p.images.first, fit: BoxFit.cover),
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: egColor(context), borderRadius: BorderRadius.circular(6)),
                  child: Text('⚡ ${l.t('egElectric')}',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .4, color: Color(0xFF05261B))),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.brand.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .6, color: c.muted)),
              const SizedBox(height: 2),
              Text(p.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.2)),
              const SizedBox(height: 4),
              Text('${_kmh(l, p.speedKmh)} · ${p.range2Km ?? p.rangeKm} ${l.t('u_km')}',
                  style: TextStyle(fontSize: 11.5, color: c.muted)),
              const SizedBox(height: 4),
              Text(fmtPrice(p.price), style: ymDisplay(context, 20)),
            ]),
          ),
        ]),
      ),
    );
  }
}

Future<void> showEgProduct(BuildContext context, EgProduct p) => showYmSheet(context, EgProductSheet(p: p));

/// Product page: gallery, price, highlights, specs, WhatsApp / call.
class EgProductSheet extends ConsumerStatefulWidget {
  final EgProduct p;
  const EgProductSheet({super.key, required this.p});
  @override
  ConsumerState<EgProductSheet> createState() => _EgProductSheetState();
}

class _EgProductSheetState extends ConsumerState<EgProductSheet> {
  int page = 0;

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final c = context.ym;
    final x = widget.p;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(
        child: YmSheetBody(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(children: [
                PageView(
                  onPageChanged: (i) => setState(() => page = i),
                  children: [for (final f in x.images) Image.asset(f, fit: BoxFit.cover, width: double.infinity)],
                ),
                if (x.images.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 10,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < x.images.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          width: i == page ? 16 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: i == page ? 1 : .55), borderRadius: BorderRadius.circular(3)),
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _EgBadge('⚡ ${l.t('egTypeBadge')}'),
            const SizedBox(height: 6),
            Text(x.title, style: context.text.headlineSmall),
          ]),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('egPrice'), style: TextStyle(fontSize: 13, color: c.muted)),
              const SizedBox(height: 2),
              Text(fmtPrice(x.price), style: ymDisplay(context, 30)),
            ]),
          ),
          Row(children: [
            for (final (i, h) in [
              ('${x.speedKmh}', l.t('u_kmh')),
              ('${x.range2Km ?? x.rangeKm}', x.range2Km == null ? l.t('egRangeShort') : l.t('egRange2Short')),
              (x.powerKw.toString(), l.t('egPowerShort')),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    Text(h.$1, style: ymDisplay(context, 20)),
                    Text(h.$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.muted)),
                  ]),
                ),
              ),
            ],
          ]),
          YmLbl(l.t('egSpecs')),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
            child: Column(children: [
              for (final (i, s) in x.specs.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: c.line))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(l.t(s.$1), style: TextStyle(fontSize: 14, color: c.muted))),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Text(s.$2(l), textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                  ]),
                ),
            ]),
          ),
          Text('✓ ${l.t('egProductNote')}', style: TextStyle(fontSize: 13, color: c.muted, height: 1.4)),
        ]),
      ),
      Container(
        padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.line))),
        child: Row(children: [
          Expanded(child: _WaBtn(label: 'WhatsApp', onTap: () => _open(egWhatsAppUri(l, x)))),
          const SizedBox(width: 8),
          Expanded(child: YmBtn('📞 ${l.t('egCall')}', kind: YmBtnKind.ghost, block: true, onTap: () => callPhone(EgContacts.phone))),
        ]),
      ),
    ]);
  }
}
