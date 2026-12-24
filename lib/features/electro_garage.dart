import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/l10n.dart';
import '../core/services.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'eg_data.dart';
import 'marketplace.dart' show fmtPrice;

export 'eg_data.dart';

// ═════════════════════════ Electro Garage ═════════════════════════
//
// The official shop inside the Market tab, styled after electrogarage.az:
// navy + yellow, Montserrat headlines, light "paper" sections. YoldashMoto
// is an Electro Garage project. Payment never goes through the app — the
// buyer writes on WhatsApp or calls.

/// Contacts as on electrogarage.az.
class EgContacts {
  static const phone = '+994997666676';
  static const phoneText = '+994 99 766 66 76';
  static const whatsapp = '994997666676';
  static const email = 'info@electrogarage.az';
  static const instagram = 'https://www.instagram.com/electroqaraj/';
  static const site = 'https://electrogarage.az/';
}

/// Palette of electrogarage.az (fixed: the shop looks the same in both themes).
class EgColors {
  static const navy = Color(0xFF172E6B);
  static const navyDeep = Color(0xFF060C20);
  static const navyInk = Color(0xFF03060F);
  static const yellow = Color(0xFFFFCB03);
  static const paper = Color(0xFFF4F6FB);
  static const ink = Color(0xFF0A1228);
  static const muted = Color(0xFF5D6A88);
  static const line = Color(0xFFE3E8F2);
  static const green = Color(0xFF1E8E5A);
}

const egLogoDark = 'assets/eg/logo.svg'; // navy, for light backgrounds
const egLogoLight = 'assets/eg/logo-light.svg'; // white, for navy backgrounds

/// Montserrat headline as on the site.
TextStyle egHead(double size, {Color color = EgColors.ink, FontWeight weight = FontWeight.w900, double height = 1.05}) =>
    TextStyle(fontFamily: 'Montserrat', fontSize: size, fontWeight: weight, color: color, height: height);

/// Small spaced caps label ("ƏN ÇOX SEÇİLƏNLƏR").
TextStyle egKicker({Color color = EgColors.navy}) =>
    TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2, color: color);

/// wa.me link with a ready message: about a model (and colour) or the shop.
Uri egWhatsAppUri(L10n l, [EgModel? m, String? color]) {
  final text = m == null
      ? l.t('egWaShop')
      : l.f('egWaOrder', {'name': color == null ? m.fullName : '${m.fullName} ($color)', 'price': fmtPrice(m.price)});
  return Uri.parse('https://wa.me/${EgContacts.whatsapp}?text=${Uri.encodeComponent(text)}');
}

Future<void> _open(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);

void openEgModel(BuildContext context, EgModel m) => context.push('/eg/${m.id}');

const _whyIcons = {
  'battery': Icons.battery_charging_full_rounded,
  'tools': Icons.build_rounded,
  'parts': Icons.settings_rounded,
  'leaf': Icons.eco_rounded,
  'bolt': Icons.bolt_rounded,
};

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

// ───────────────────────── Shared pieces ─────────────────────────

/// "Listings | ● Electro Garage" switch at the top of the Market tab.
class EgSegment extends StatelessWidget {
  /// ads | parts | shop
  final String tab;
  final ValueChanged<String> onChanged;
  final L10n l;
  const EgSegment({super.key, required this.tab, required this.onChanged, required this.l});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final shop = tab == 'shop';
    Widget btn(String v, Widget child) => Expanded(
          flex: v == 'shop' ? 4 : 3,
          child: Semantics(
            selected: tab == v,
            button: true,
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: tab == v ? (shop ? EgColors.yellow : p.surface) : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: tab == v ? const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))] : null,
                ),
                alignment: Alignment.center,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: tab == v ? (shop ? EgColors.navyDeep : p.ink) : (shop ? Colors.white70 : p.muted)),
                  child: child,
                ),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: shop ? Colors.white.withValues(alpha: .1) : p.soft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: shop ? Colors.white24 : p.line),
      ),
      child: Row(children: [
        btn('ads', Text(l.t('egSegAds'), maxLines: 1, overflow: TextOverflow.ellipsis)),
        btn('parts', Text(l.t('partsTab'), maxLines: 1, overflow: TextOverflow.ellipsis)),
        btn(
          'shop',
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: shop ? EgColors.navy : EgColors.yellow, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            const Flexible(child: Text('Electro Garage', maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
      ]),
    );
  }
}

/// Yellow pill button / outline button of the site.
class EgButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool primary, onDark, arrow;
  final IconData? icon;
  const EgButton(this.label,
      {super.key, required this.onTap, this.primary = true, this.onDark = false, this.arrow = false, this.icon});
  @override
  Widget build(BuildContext context) {
    final fg = primary ? EgColors.navyDeep : (onDark ? Colors.white : EgColors.navy);
    return Material(
      color: primary ? EgColors.yellow : Colors.transparent,
      shape: StadiumBorder(
          side: primary ? BorderSide.none : BorderSide(color: onDark ? Colors.white54 : EgColors.navy, width: 1.6)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
            Flexible(
              child: Text(label,
                  textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: fg)),
            ),
            if (arrow) ...[const SizedBox(width: 8), Icon(Icons.arrow_forward_rounded, size: 18, color: fg)],
          ]),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final bool yellow;
  const _Badge(this.text, {this.yellow = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: yellow ? EgColors.yellow : EgColors.navy, borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: yellow ? EgColors.navyDeep : Colors.white)),
      );
}

/// "% Nağd alışda endirim" chip.
/// Old price struck through and the saving, or the cash-deal chip.
List<Widget> _deals(L10n l, EgModel m, {bool onDark = false}) => [
      if (m.oldPrice != null) ...[
        Text(fmtPrice(m.oldPrice!),
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.lineThrough,
                color: onDark ? Colors.white54 : EgColors.muted)),
        _DealChip(l, text: l.f('egSave', {'n': fmtPrice(m.oldPrice! - m.price)})),
      ],
      if (m.cashDiscount) _DealChip(l),
    ];

class _DealChip extends StatelessWidget {
  final L10n l;
  final String? text;
  const _DealChip(this.l, {this.text});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: EgColors.green.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: EgColors.green.withValues(alpha: .3)),
        ),
        child: Text('% ${text ?? l.t('egCashDeal')}',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: EgColors.green)),
      );
}

/// "⚡ Bosch mühərrik" chip.
class _HlChip extends StatelessWidget {
  final String text;
  final bool gift, onDark;
  const _HlChip(this.text, {this.gift = false, this.onDark = false});
  @override
  Widget build(BuildContext context) {
    final bg = onDark
        ? Colors.white.withValues(alpha: .08)
        : gift
            ? EgColors.yellow.withValues(alpha: .18)
            : const Color(0xFFE9EEFA);
    final border = onDark
        ? Colors.white24
        : gift
            ? EgColors.yellow.withValues(alpha: .6)
            : const Color(0xFFD5DDF0);
    final fg = onDark
        ? Colors.white
        : gift
            ? const Color(0xFF6B5200)
            : EgColors.navy;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.bolt_rounded, size: 14, color: EgColors.yellow),
        const SizedBox(width: 3),
        Flexible(child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg))),
      ]),
    );
  }
}

/// Section heading: yellow line + kicker, big title, optional text.
class _SectionHead extends StatelessWidget {
  final String kicker, title;
  final String? text;
  final bool dark;
  const _SectionHead(this.kicker, this.title, {this.text, this.dark = false});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 28, height: 2, color: EgColors.yellow),
          const SizedBox(width: 10),
          Flexible(child: Text(kicker, style: egKicker(color: dark ? EgColors.yellow : EgColors.navy))),
        ]),
        const SizedBox(height: 10),
        Text(title, style: egHead(26, color: dark ? Colors.white : EgColors.ink, weight: FontWeight.w800, height: 1.15)),
        if (text != null) ...[
          const SizedBox(height: 10),
          Text(text!, style: TextStyle(fontSize: 15, height: 1.5, color: dark ? Colors.white70 : EgColors.muted)),
        ],
      ]);
}

/// Big number + unit + caption ("75 km/saat · Maks. sürət").
class _Stat extends StatelessWidget {
  final String value, unit, label;
  const _Stat(this.value, this.unit, this.label);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: value, style: egHead(28, color: EgColors.yellow)),
          TextSpan(text: ' $unit', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: EgColors.yellow)),
        ])),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
      ]);
}

LinearGradient _heroShade() => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        EgColors.navyInk.withValues(alpha: .85),
        EgColors.navyDeep.withValues(alpha: .72),
        EgColors.navyInk.withValues(alpha: .97),
      ],
    );

// ───────────────────────── Shop (Market tab) ─────────────────────────

/// The Electro Garage section of the Market tab: a page of its own, styled
/// like electrogarage.az. [segment] is the Listings / Electro Garage switch.
class EgShopView extends ConsumerStatefulWidget {
  final Widget segment;
  const EgShopView({super.key, required this.segment});
  @override
  ConsumerState<EgShopView> createState() => _EgShopViewState();
}

class _EgShopViewState extends ConsumerState<EgShopView> {
  final _models = GlobalKey();

  void _toModels() {
    final c = _models.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    const pad = EdgeInsets.symmetric(horizontal: 18);
    return ColoredBox(
      color: EgColors.paper,
      child: ListView(padding: EdgeInsets.zero, children: [
        _Hero(segment: widget.segment, l: l, onModels: _toModels),
        _Marquee(l: l),

        // ── Most chosen: TC and TSx ──
        Padding(
          key: _models,
          padding: const EdgeInsets.fromLTRB(18, 32, 18, 0),
          child: _SectionHead(l.t('egMostChosen'), l.t('egMostChosenTitle'), text: l.t('egMostChosenText')),
        ),
        for (final m in egModels.where((m) => m.popular))
          Padding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 0), child: EgModelCard(m: m)),

        // ── All models ──
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 40, 18, 16),
          child: _SectionHead(l.t('egSeries'), l.t('egSeriesTitle'), text: l.t('egSeriesText')),
        ),
        _SeriesRow(models: egModels, l: l),

        // ── Why electric ──
        Container(
          margin: const EdgeInsets.only(top: 40),
          padding: const EdgeInsets.fromLTRB(18, 32, 18, 24),
          color: EgColors.navyDeep,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _SectionHead(l.t('egWhy'), l.t('egWhyTitle'), text: l.t('egWhyText'), dark: true),
            const SizedBox(height: 20),
            for (final w in egWhy)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .05),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withValues(alpha: .1)),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: EgColors.yellow, borderRadius: BorderRadius.circular(12)),
                    child: Icon(_whyIcons[w.$1] ?? Icons.bolt_rounded, color: EgColors.navyDeep),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(w.$2, style: egHead(16, color: Colors.white, weight: FontWeight.w800, height: 1.2)),
                      const SizedBox(height: 4),
                      Text(w.$3, style: const TextStyle(fontSize: 13.5, height: 1.45, color: Colors.white70)),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),

        // ── Compare ──
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 36, 18, 16),
          child: _SectionHead(l.t('egCompare'), l.t('egCompareTitle')),
        ),
        _CompareTable(l: l),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
          child: Text(l.t('egRangeNote'), style: const TextStyle(fontSize: 12, color: EgColors.muted, height: 1.4)),
        ),

        // ── Savings ──
        Padding(padding: const EdgeInsets.fromLTRB(18, 36, 18, 0), child: _Savings(l: l)),

        // ── FAQ ──
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 36, 18, 12),
          child: _SectionHead(l.t('egFaq'), l.t('egFaqTitle')),
        ),
        for (final f in egFaq) Padding(padding: pad, child: _FaqTile(q: f.$1, a: f.$2)),

        // ── Contact ──
        Padding(padding: const EdgeInsets.fromLTRB(18, 32, 18, 0), child: EgContactCard(l: l)),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          child: Text(l.t('egSourceNote'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: EgColors.muted, height: 1.4)),
        ),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  final Widget segment;
  final L10n l;
  final VoidCallback onModels;
  const _Hero({required this.segment, required this.l, required this.onModels});
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final featured = egModelById('tsx')!;
    return Stack(children: [
      Positioned.fill(child: Image.asset(egImg('tc-banner.webp'), fit: BoxFit.cover)),
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: _heroShade()))),
      Padding(
        padding: EdgeInsets.fromLTRB(18, top + 12, 18, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          segment,
          const SizedBox(height: 22),
          SvgPicture.asset(egLogoLight, height: 28, semanticsLabel: 'Electro Garage'),
          const SizedBox(height: 26),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 7), child: Container(width: 22, height: 2, color: EgColors.yellow)),
            const SizedBox(width: 10),
            Expanded(child: Text(l.t('egHeroKicker'), style: egKicker(color: EgColors.yellow).copyWith(height: 1.4))),
          ]),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.t('egHeroL1'), style: egHead(40, color: Colors.white, height: 1.05)),
              Text(l.t('egHeroL2'), style: egHead(40, color: EgColors.yellow, height: 1.05)),
            ]),
          ),
          const SizedBox(height: 14),
          Text(l.t('egHeroSub'), style: const TextStyle(fontSize: 15.5, height: 1.5, color: Colors.white70)),
          const SizedBox(height: 22),
          Wrap(spacing: 10, runSpacing: 10, children: [
            EgButton(l.t('egSeeModels'), onTap: onModels, arrow: true),
            EgButton(l.t('egWriteWa'), onTap: () => _open(egWhatsAppUri(l)), primary: false, onDark: true),
          ]),
          const SizedBox(height: 26),
          GestureDetector(
            onTap: () => openEgModel(context, featured),
            child: Container(
              padding: const EdgeInsets.only(left: 12),
              decoration: const BoxDecoration(border: Border(left: BorderSide(color: EgColors.yellow, width: 2))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.t('egNow'), style: egKicker(color: Colors.white54)),
                const SizedBox(height: 4),
                Text('TC · TSx', style: egHead(22, color: Colors.white)),
                const SizedBox(height: 2),
                Text('${fmtPrice(featured.price)} · ${featured.speed} ${l.t('flKmh')}',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: EgColors.yellow)),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Yellow band with the site's claims.
class _Marquee extends StatelessWidget {
  final L10n l;
  const _Marquee({required this.l});
  @override
  Widget build(BuildContext context) {
    final items = ['egM1', 'egM2', 'egM3', 'egM4', 'egM5', 'egM6'].map(l.t).toList();
    return Container(
      height: 44,
      color: EgColors.yellow,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: items.length,
        separatorBuilder: (_, __) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Icon(Icons.bolt_rounded, size: 16, color: EgColors.navyDeep),
        ),
        itemBuilder: (_, i) => Center(
          child: Text(items[i],
              style: egHead(13, color: EgColors.navyDeep, weight: FontWeight.w800).copyWith(letterSpacing: 1)),
        ),
      ),
    );
  }
}

/// White model card with colour swatches (the "TC və TSx" cards of the site).
class EgModelCard extends ConsumerStatefulWidget {
  final EgModel m;
  const EgModelCard({super.key, required this.m});
  @override
  ConsumerState<EgModelCard> createState() => _EgModelCardState();
}

class _EgModelCardState extends ConsumerState<EgModelCard> {
  int color = 0;
  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final m = widget.m;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: EgColors.line),
        boxShadow: const [BoxShadow(color: Color(0x140A1228), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (m.popular) ...[_Badge('★ ${l.t('egPopular')}'), const SizedBox(width: 8)],
          Expanded(
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Container(width: 8, height: 8, decoration: const BoxDecoration(color: EgColors.green, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(l.t('egInStock'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: EgColors.green)),
              ),
            ]),
          ),
        ]),
        GestureDetector(
          onTap: () => openEgModel(context, m),
          child: AspectRatio(
            aspectRatio: 1000 / 691,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Image.asset(egImg(m.colors[color].img), key: ValueKey(color), fit: BoxFit.contain),
            ),
          ),
        ),
        Text(m.name, style: egHead(34, color: EgColors.navy)),
        const SizedBox(height: 4),
        Text(context.upper(m.tag), style: egKicker(color: EgColors.muted).copyWith(letterSpacing: 1.5)),
        const SizedBox(height: 12),
        _Swatches(m: m, selected: color, onTap: (i) => setState(() => color = i)),
        const Divider(height: 32, color: EgColors.line),
        Row(children: [
          Expanded(child: _MiniStat('${m.speed}', l.t('flKmh'))),
          const _VLine(),
          Expanded(child: _MiniStat('${m.range1}', l.t('egKm1'))),
          if (m.range2 != null) ...[const _VLine(), Expanded(child: _MiniStat('${m.range2}', l.t('egKm2')))],
        ]),
        const Divider(height: 32, color: EgColors.line),
        if (m.highlights.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final h in m.highlights) _HlChip(h, gift: h.contains('hədiyyə')),
          ]),
          const SizedBox(height: 18),
        ],
        Text(l.t('egPrice'), style: egKicker(color: EgColors.muted)),
        const SizedBox(height: 4),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 6, children: [
          Text(fmtPrice(m.price), style: egHead(32, color: EgColors.navy)),
          ..._deals(l, m),
        ]),
        const SizedBox(height: 16),
        EgButton(l.t('egMore'), onTap: () => openEgModel(context, m), arrow: true),
        const SizedBox(height: 10),
        EgButton(l.t('egOrder'), onTap: () => _open(egWhatsAppUri(l, m, m.colors[color].name)), primary: false),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String value, label;
  const _MiniStat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: egHead(24, color: EgColors.navy)),
        const SizedBox(height: 4),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: EgColors.muted)),
      ]);
}

class _VLine extends StatelessWidget {
  const _VLine();
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 44, color: EgColors.line);
}

class _Swatches extends StatelessWidget {
  final EgModel m;
  final int selected;
  final ValueChanged<int> onTap;
  final bool named;
  const _Swatches({required this.m, required this.selected, required this.onTap, this.named = false});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (i, c) in m.colors.indexed)
          Semantics(
            button: true,
            selected: i == selected,
            label: c.name,
            child: GestureDetector(
              onTap: () => onTap(i),
              child: Container(
                padding: EdgeInsets.fromLTRB(4, 4, named ? 14 : 4, 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: i == selected ? EgColors.navy : EgColors.line, width: i == selected ? 2 : 1.4),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration:
                        BoxDecoration(color: Color(c.hex), shape: BoxShape.circle, border: Border.all(color: Colors.black12)),
                  ),
                  if (named) ...[
                    const SizedBox(width: 8),
                    Text(c.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: EgColors.ink)),
                  ],
                ]),
              ),
            ),
          ),
      ]);
}

/// Horizontal row of photo cards, one per model.
class _SeriesRow extends StatelessWidget {
  final List<EgModel> models;
  final L10n l;
  const _SeriesRow({required this.models, required this.l});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 330,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          itemCount: models.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => _SeriesCard(m: models[i], l: l),
        ),
      );
}

class _SeriesCard extends StatelessWidget {
  final EgModel m;
  final L10n l;
  const _SeriesCard({required this.m, required this.l});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => openEgModel(context, m),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            width: 260,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(egImg(m.banner), fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [.3, 1],
                    colors: [Colors.transparent, Color(0xF003060F)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                  _Badge(m.popular ? '★ ${l.t('egPopular')}' : context.upper(m.tag), yellow: !m.popular),
                  const SizedBox(height: 10),
                  Text(m.name, style: egHead(26, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text(l.f('egSpeedRange', {'speed': '${m.speed}', 'range': '${m.range}'}),
                      style: const TextStyle(fontSize: 13, color: Colors.white70)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(fmtPrice(m.price), style: egHead(20, color: EgColors.yellow)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text('${l.t('egMoreShort')} →',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _CompareTable extends StatelessWidget {
  final L10n l;
  const _CompareTable({required this.l});
  @override
  Widget build(BuildContext context) {
    final rows = <(String, String Function(EgModel))>[
      (l.t('egPriceRow'), (m) => fmtPrice(m.price)),
      (l.t('egMaxSpeed'), (m) => '${m.speed} ${l.t('flKmh')}'),
      (l.t('egRange1Row'), (m) => '${m.range1} km'),
      (l.t('egRange2Row'), (m) => m.range2 == null ? '—' : '${m.range2} km'),
      (l.t('egMaxPower'), (m) => '${_num(m.power)} kW'),
      (l.t('egTorque'), (m) => m.torque == null ? '—' : '${m.torque} Nm'),
      (l.t('egFullCharge'), (m) => m.charge),
      (l.t('egBattery'), (m) => egCompareBattery[m.id] ?? '—'),
      (l.t('egSeat'), (m) => egCompareSeat[m.id] ?? '—'),
    ];
    Widget cell(String t, {bool head = false, bool first = false, VoidCallback? onTap}) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: first ? 128 : 132,
            padding: const EdgeInsets.all(12),
            child: Text(t,
                style: head
                    ? egHead(15, color: EgColors.navy, weight: FontWeight.w800)
                    : TextStyle(
                        fontSize: 13.5,
                        fontWeight: first ? FontWeight.w600 : FontWeight.w500,
                        color: first ? EgColors.muted : EgColors.ink)),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        decoration:
            BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: EgColors.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            cell('', first: true),
            for (final m in egModels) cell(m.name, head: true, onTap: () => openEgModel(context, m)),
          ]),
          for (final r in rows)
            Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: EgColors.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                cell(r.$1, first: true),
                for (final m in egModels) cell(r.$2(m)),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Savings extends StatefulWidget {
  final L10n l;
  const _Savings({required this.l});
  @override
  State<_Savings> createState() => _SavingsState();
}

class _SavingsState extends State<_Savings> {
  double km = 30, fuel = 1.10;
  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final (petrol, electric) = egYearlyCost(dailyKm: km.round(), fuelPrice: fuel);
    Widget row(String label, String value, {bool big = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 14, color: big ? Colors.white : Colors.white70))),
            Text(value, style: egHead(big ? 26 : 18, color: big ? EgColors.yellow : Colors.white)),
          ]),
        );
    final slider = SliderTheme.of(context).copyWith(
      activeTrackColor: EgColors.yellow,
      thumbColor: EgColors.yellow,
      inactiveTrackColor: Colors.white24,
      overlayColor: EgColors.yellow.withValues(alpha: .15),
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [EgColors.navy, EgColors.navyDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _SectionHead(l.t('egCalc'), l.t('egCalcTitle'), text: l.t('egCalcText'), dark: true),
        const SizedBox(height: 18),
        Text(l.f('egDailyKm', {'n': '${km.round()}'}), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        SliderTheme(
          data: slider,
          child: Slider(value: km, min: 5, max: 150, divisions: 29, onChanged: (v) => setState(() => km = v)),
        ),
        Text(l.f('egFuelPrice', {'p': fuel.toStringAsFixed(2)}),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        SliderTheme(
          data: slider,
          child: Slider(value: fuel, min: .8, max: 2, divisions: 24, onChanged: (v) => setState(() => fuel = v)),
        ),
        const Divider(color: Colors.white24, height: 20),
        row(l.t('egPetrolYear'), '$petrol ₼'),
        row(l.t('egElectricYear'), '$electric ₼'),
        const Divider(color: Colors.white24, height: 20),
        row(l.t('egSavedYear'), '${petrol - electric} ₼', big: true),
        const SizedBox(height: 8),
        Text(l.t('egCalcNote'), style: const TextStyle(fontSize: 11.5, color: Colors.white54, height: 1.4)),
      ]),
    );
  }
}

class _FaqTile extends StatelessWidget {
  final String q, a;
  const _FaqTile({required this.q, required this.a});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: EgColors.line)),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            iconColor: EgColors.navy,
            collapsedIconColor: EgColors.navy,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Text(q,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: EgColors.ink, height: 1.35)),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(a, style: const TextStyle(fontSize: 14, color: EgColors.muted, height: 1.5)),
              ),
            ],
          ),
        ),
      ),
      );
}

/// Navy contact block: address, phone, e-mail, delivery; WhatsApp / call / Instagram.
class EgContactCard extends StatelessWidget {
  final L10n l;
  final EgModel? m;
  const EgContactCard({super.key, required this.l, this.m});
  @override
  Widget build(BuildContext context) {
    Widget info(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: egKicker(color: EgColors.yellow).copyWith(fontSize: 11)),
            const SizedBox(height: 4),
            Text(v, style: const TextStyle(fontSize: 15, height: 1.4, color: Colors.white, fontWeight: FontWeight.w500)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: EgColors.navyDeep, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _SectionHead(
          l.t('egContact'),
          m == null ? l.t('egContactTitle') : l.f('egCanBeYours', {'name': m!.name}),
          text: l.t('egContactText'),
          dark: true,
        ),
        const SizedBox(height: 20),
        info(l.t('egAddressLbl'), l.t('egAddress')),
        info(l.t('egPhoneLbl'), EgContacts.phoneText),
        info(l.t('egEmailLbl'), EgContacts.email),
        info(l.t('egDeliveryLbl'), l.t('egDelivery')),
        const SizedBox(height: 4),
        EgButton(l.t('egWriteWa'), onTap: () => _open(egWhatsAppUri(l, m)), arrow: true),
        const SizedBox(height: 10),
        EgButton(l.t('egCall'),
            onTap: () => callPhone(EgContacts.phone), primary: false, onDark: true, icon: Icons.call_rounded),
        const SizedBox(height: 10),
        EgButton('Instagram · @electroqaraj',
            onTap: () => _open(Uri.parse(EgContacts.instagram)), primary: false, onDark: true),
      ]),
    );
  }
}

// ───────────────────────── Model page ─────────────────────────

/// One model, laid out like the model pages of electrogarage.az.
class EgModelScreen extends ConsumerStatefulWidget {
  final String id;
  const EgModelScreen({super.key, required this.id});
  @override
  ConsumerState<EgModelScreen> createState() => _EgModelScreenState();
}

class _EgModelScreenState extends ConsumerState<EgModelScreen> {
  int color = 0;
  bool solidBar = false; // navy top bar once the hero has scrolled away

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final m = egModelById(widget.id);
    if (m == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(l.t('errLoad'))));
    final top = MediaQuery.of(context).padding.top;
    final c = m.colors[color];
    final checks = [
      if (m.highlights.isNotEmpty) ...[l.t('egChkGift'), l.t('egChk2h'), l.t('egChkBosch')],
      l.t('egChkTest'),
      l.t('egChkService'),
      l.t('egChkHome'),
    ];
    return Scaffold(
      backgroundColor: EgColors.paper,
      body: Stack(children: [
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical) {
              final solid = n.metrics.pixels > 40;
              if (solid != solidBar) setState(() => solidBar = solid);
            }
            return false;
          },
          child: ListView(padding: EdgeInsets.zero, children: [
          // ── Hero ──
          Stack(children: [
            Positioned.fill(child: Image.asset(egImg(m.banner), fit: BoxFit.cover)),
            Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: _heroShade()))),
            Padding(
              padding: EdgeInsets.fromLTRB(18, top + 68, 18, 26),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Badge([if (m.popular) '★ ${l.t('egPopular')}', context.upper(m.tag)].join(' · '), yellow: true),
                const SizedBox(height: 18),
                Text(m.brand.toUpperCase(), style: egKicker(color: Colors.white54).copyWith(letterSpacing: 5)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(context.upper(m.name), style: egHead(48, color: Colors.white)),
                ),
                const SizedBox(height: 8),
                Text(m.slogan, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: EgColors.yellow)),
                if (m.highlights.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final h in m.highlights) _HlChip(h, onDark: true)]),
                ],
                const SizedBox(height: 18),
                Text(l.t('egPrice'), style: egKicker(color: Colors.white54)),
                const SizedBox(height: 4),
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 6, children: [
                  Text(fmtPrice(m.price), style: egHead(36, color: Colors.white)),
                  ..._deals(l, m, onDark: true),
                ]),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: EgButton(l.t('egOrderWa'), onTap: () => _open(egWhatsAppUri(l, m, c.name)), arrow: true),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: EgButton(l.t('egCall'),
                      onTap: () => callPhone(EgContacts.phone), primary: false, onDark: true, icon: Icons.call_rounded),
                ),
                const Divider(height: 40, color: Colors.white24),
                Row(children: [
                  Expanded(child: _Stat('${m.speed}', l.t('flKmh'), l.t('egMaxSpeedShort'))),
                  Expanded(child: _Stat('${m.range1}', 'km', m.range2 == null ? l.t('egRangeShort') : l.t('egWith1'))),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                      child: m.range2 != null
                          ? _Stat('${m.range2}', 'km', l.t('egWith2'))
                          : m.torque != null
                              ? _Stat('${m.torque}', 'Nm', l.t('egTorque'))
                              : _Stat(m.charge.split(' ').first, m.charge.split(' ').skip(1).join(' '), l.t('egFullCharge'))),
                  Expanded(child: _Stat(_num(m.power), 'kW', l.t('egMotorPower'))),
                ]),
              ]),
            ),
          ]),

          // ── Colour picker ──
          Container(
            height: 250,
            margin: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(
              gradient: RadialGradient(radius: .7, colors: [Color(0x44FFE066), Color(0x00F4F6FB)]),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Padding(
                key: ValueKey(c.img),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Image.asset(egImg(c.img), fit: BoxFit.contain),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: EgColors.line),
                boxShadow: const [BoxShadow(color: Color(0x140A1228), blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(width: 28, height: 2, color: EgColors.yellow),
                  const SizedBox(width: 10),
                  Text(l.t('egPickColor'), style: egKicker()),
                ]),
                const SizedBox(height: 12),
                Text(m.name, style: egHead(32, color: EgColors.navy)),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${l.t('egColor')}: ', style: const TextStyle(color: EgColors.muted)),
                  TextSpan(text: c.name, style: const TextStyle(fontWeight: FontWeight.w700, color: EgColors.ink)),
                ])),
                const SizedBox(height: 14),
                _Swatches(m: m, selected: color, named: true, onTap: (i) => setState(() => color = i)),
                const Divider(height: 36, color: EgColors.line),
                Text(l.t('egPrice'), style: egKicker(color: EgColors.muted)),
                const SizedBox(height: 4),
                Text(fmtPrice(m.price), style: egHead(34, color: EgColors.navy)),
                if (m.cashDiscount || m.oldPrice != null) ...[
                  const SizedBox(height: 8),
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 6, children: _deals(l, m)),
                ],
                const Divider(height: 36, color: EgColors.line),
                for (final t in checks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(color: EgColors.yellow, shape: BoxShape.circle),
                        child: const Icon(Icons.check_rounded, size: 15, color: EgColors.navyDeep),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(t, style: const TextStyle(fontSize: 15, color: EgColors.ink, height: 1.35))),
                    ]),
                  ),
                const SizedBox(height: 10),
                EgButton(l.t('egOrderColor'), onTap: () => _open(egWhatsAppUri(l, m, c.name)), arrow: true),
              ]),
            ),
          ),

          // ── Stats band ──
          Container(
            margin: const EdgeInsets.only(top: 36),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 30),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  colors: [EgColors.navy, EgColors.navyDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
            child: Column(children: [
              Row(children: [
                Expanded(child: _Stat('${m.speed}', l.t('flKmh'), l.t('egMaxSpeed'))),
                Expanded(child: _Stat('${m.range}', 'km', m.range2 == null ? l.t('egRangeShort') : l.t('egRange2Long'))),
              ]),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                    child: m.torque != null
                        ? _Stat('${m.torque}', 'Nm', l.t('egTorque'))
                        : _Stat(m.charge.split(' ').first, m.charge.split(' ').skip(1).join(' '), l.t('egFullCharge'))),
                Expanded(child: _Stat(_num(m.power), 'kW', l.t('egMotorPower'))),
              ]),
            ]),
          ),

          // ── About + details ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 36, 18, 0),
            child: _SectionHead(l.t('egAbout'), m.slogan, text: m.long),
          ),
          if (m.details.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
              child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .9,
              children: [
                for (final d in m.details)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.asset(egImg(d.img), fit: BoxFit.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [.5, 1],
                            colors: [Colors.transparent, Color(0xD003060F)],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Text(d.title,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                    ]),
                  ),
              ],
            ),
          ),

          // ── Gallery ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 36, 18, 14),
            child: _SectionHead(l.t('egGallery'), l.t('egGalleryTitle'), text: l.t('egGalleryText')),
          ),
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: m.gallery.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => _openGallery(context, m, i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(aspectRatio: 1.5, child: Image.asset(egImg(m.gallery[i]), fit: BoxFit.cover)),
                ),
              ),
            ),
          ),

          // ── Specs ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 36, 18, 14),
            child: _SectionHead(l.t('egSpecs'), l.t('egSpecsTitle')),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: EgColors.line)),
              child: Column(children: [
                for (final (i, s) in [
                  (l.t('egPriceRow'), m.cashDiscount ? '${fmtPrice(m.price)}\n${l.t('egCashDealLower')}' : fmtPrice(m.price)),
                  (l.t('egColors'), m.colors.map((c) => c.name).join(', ')),
                  ...m.specs,
                ].indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: EgColors.line))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Text(s.$1, style: const TextStyle(fontSize: 14, color: EgColors.muted))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(s.$2,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: EgColors.ink)),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: Text(l.t('egRangeNote'), style: const TextStyle(fontSize: 12, color: EgColors.muted, height: 1.4)),
          ),

          // ── Contact ──
          Padding(padding: const EdgeInsets.fromLTRB(18, 32, 18, 0), child: EgContactCard(l: l, m: m)),

          // ── Other models ──
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 36, 18, 14),
            child: _SectionHead(l.t('egOthers'), l.t('egOthersTitle')),
          ),
          _SeriesRow(models: egModels.where((o) => o.id != m.id).toList(), l: l),
          SizedBox(height: 32 + MediaQuery.of(context).padding.bottom),
        ]),
        ),

        // ── Top bar: see-through over the hero, navy below it ──
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.fromLTRB(8, top + 6, 12, 6),
            decoration: BoxDecoration(
              color: solidBar ? EgColors.navyDeep.withValues(alpha: .97) : Colors.transparent,
              boxShadow: solidBar ? const [BoxShadow(color: Color(0x3303060F), blurRadius: 12, offset: Offset(0, 4))] : null,
            ),
            child: Row(children: [
            IconButton(
              tooltip: l.t('back'),
              onPressed: () => context.canPop() ? context.pop() : context.go('/market'),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: .14)),
            ),
            const SizedBox(width: 8),
            SvgPicture.asset(egLogoLight, height: 22, semanticsLabel: 'Electro Garage'),
            const Spacer(),
            IconButton(
              tooltip: l.t('egCall'),
              onPressed: () => callPhone(EgContacts.phone),
              icon: const Icon(Icons.call_rounded, color: EgColors.navyDeep),
              style: IconButton.styleFrom(backgroundColor: EgColors.yellow),
            ),
          ]),
          ),
        ),
      ]),
    );
  }
}

/// Full-screen, zoomable gallery.
void _openGallery(BuildContext context, EgModel m, int start) {
  Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (ctx) => Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView(
          controller: PageController(initialPage: start),
          children: [
            for (final f in m.gallery)
              InteractiveViewer(maxScale: 4, child: Center(child: Image.asset(egImg(f), fit: BoxFit.contain))),
          ],
        ),
        Positioned(
          right: 12,
          top: MediaQuery.of(ctx).padding.top + 8,
          child: IconButton(
            onPressed: () => Navigator.of(ctx).pop(),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            style: IconButton.styleFrom(backgroundColor: Colors.white24),
          ),
        ),
      ]),
    ),
  ));
}
