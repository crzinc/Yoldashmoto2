import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'l10n.dart' show upperFor;
import 'theme.dart';

/// YoldashMoto UI kit — the component vocabulary of "Yoldaş Moto Demo.html":
/// h1 / lbl / card / tag / pill / chip / btn / cta / kv / sheet.

// ───────────────────────────── Typography ─────────────────────────────

/// Upper case in the app's language ("i" → "İ" in Azerbaijani).
extension YmUpper on BuildContext {
  String upper(String s) => upperFor(Localizations.maybeLocaleOf(this)?.languageCode ?? 'en', s);
}

/// Montserrat uppercase headline (demo `h1`).
class YmH1 extends StatelessWidget {
  final String text;
  final double size;
  final Color? color;
  const YmH1(this.text, {super.key, this.size = 30, this.color});
  @override
  Widget build(BuildContext context) =>
      Text(context.upper(text), style: context.text.displaySmall?.copyWith(fontSize: size, color: color));
}

/// Small uppercase label (demo `.lbl`).
class YmLbl extends StatelessWidget {
  final String text;
  const YmLbl(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(context.upper(text), style: context.text.labelMedium);
}

// ───────────────────────────── Scaffolds ─────────────────────────────

/// Pushed screen: back button + Montserrat title, optional sticky bottom.
class YmScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? bottomBar;
  final List<Widget>? actions;
  const YmScaffold({super.key, required this.title, required this.body, this.bottomBar, this.actions});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(context.upper(title)),
          actions: actions,
          // Opened directly (deep link, push): no back button, keep a margin.
          titleSpacing: ModalRoute.of(context)?.canPop == true ? 0 : YmSpace.page,
        ),
        body: SafeArea(bottom: bottomBar == null, child: body),
        bottomNavigationBar: bottomBar == null ? null : YmBottomBar(child: bottomBar!),
      );
}

/// Tab-root screen (demo `.pad`): H1, optional subtitle, 14px rhythm.
class YmPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? header;
  final Future<void> Function()? onRefresh;
  final EdgeInsets padding;
  final double gap;
  const YmPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.children,
    this.header,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(YmSpace.page, 0, YmSpace.page, YmSpace.xxl),
    this.gap = 14,
  });

  @override
  Widget build(BuildContext context) {
    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(SizedBox(height: gap));
      spaced.add(children[i]);
    }
    Widget list = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      slivers: [
        SliverToBoxAdapter(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.lg, YmSpace.page, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [Expanded(child: YmH1(title)), ...actions]),
                if (subtitle != null) ...[
                  const SizedBox(height: 8),
                  Text(subtitle!, style: context.text.bodyLarge?.copyWith(color: context.muted)),
                ],
                const SizedBox(height: 14),
              ]),
            ),
          ),
        ),
        if (header != null)
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(bottom: 14), child: header!)),
        SliverPadding(padding: padding, sliver: SliverList(delegate: SliverChildListDelegate(spaced))),
      ],
    );
    if (onRefresh != null) {
      list = RefreshIndicator(
          onRefresh: onRefresh!, color: context.ym.accent, backgroundColor: context.ym.surface, child: list);
    }
    return Scaffold(body: list);
  }
}

class YmBottomBar extends StatelessWidget {
  final Widget child;
  const YmBottomBar({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        decoration:
            BoxDecoration(color: context.ym.surface, border: Border(top: BorderSide(color: context.ym.line))),
        child: SafeArea(
          top: false,
          child: Padding(padding: const EdgeInsets.fromLTRB(YmSpace.page, 12, YmSpace.page, 12), child: child),
        ),
      );
}

// ───────────────────────────── Surfaces ─────────────────────────────

/// Demo `.card`: white, 1px border, radius 16, padding 14, gap 9.
class YmCard extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  final double gap;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;
  final CrossAxisAlignment cross;
  const YmCard(
      {super.key,
      required this.children,
      this.padding = const EdgeInsets.all(14),
      this.gap = 9,
      this.borderColor,
      this.borderWidth = 1,
      this.onTap,
      this.cross = CrossAxisAlignment.stretch});
  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(SizedBox(height: gap));
      items.add(children[i]);
    }
    return Material(
      color: context.ym.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YmRadii.lg),
          side: BorderSide(color: borderColor ?? context.ym.line, width: borderWidth)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: items)),
      ),
    );
  }
}

/// Amber call-to-action block (demo `.cta`).
class YmCta extends StatelessWidget {
  final String text;
  final String button;
  final VoidCallback onTap;
  const YmCta({super.key, required this.text, required this.button, required this.onTap});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.ym.accent, borderRadius: BorderRadius.circular(YmRadii.lg)),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: context.ym.onAccent, height: 1.35)),
          ),
          const SizedBox(width: 12),
          YmBtn(button, onTap: onTap, small: true),
        ]),
      );
}

/// Dashed muted note (demo `.demo`).
class YmNote extends StatelessWidget {
  final String text;
  final TextAlign align;
  const YmNote(this.text, {super.key, this.align = TextAlign.start});
  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashedRRect(context.ym.line),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: context.ym.soft, borderRadius: BorderRadius.circular(YmRadii.sm)),
          child: Text(text, textAlign: align, style: TextStyle(fontSize: 12.5, color: context.muted, height: 1.35)),
        ),
      );
}

class _DashedRRect extends CustomPainter {
  final Color color;
  _DashedRRect(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(YmRadii.sm)));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, (d + 4).clamp(0, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect o) => o.color != color;
}

/// Dashed empty-state block (demo `.empty`).
class YmEmptyBox extends StatelessWidget {
  final String text;
  const YmEmptyBox(this.text, {super.key});
  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashedRRect(context.ym.line),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
        ),
      );
}

/// Key–value list (demo `dl.kv`).
class YmKv extends StatelessWidget {
  final List<(String, String?)> rows;
  const YmKv(this.rows, {super.key});
  @override
  Widget build(BuildContext context) {
    final r = rows.where((e) => e.$2 != null && e.$2!.isNotEmpty).toList();
    if (r.isEmpty) return const SizedBox.shrink();
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      children: [
        for (final e in r)
          TableRow(children: [
            Padding(
              padding: const EdgeInsets.only(right: 14, bottom: 6),
              child: Text(e.$1, style: TextStyle(fontSize: 14.5, color: context.muted)),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(e.$2!, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
            ),
          ]),
      ],
    );
  }
}

// ───────────────────────────── Buttons ─────────────────────────────

enum YmBtnKind { ink, accent, sos, ghost, ok, blue, light }

/// Demo `.btn` with variants `.accent .sos .ghost .ok` and `.sm .block`.
class YmBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final YmBtnKind kind;
  final bool small, block, busy;
  final IconData? icon;
  final String? emoji;

  /// Always dark ink (used on amber CTA in dark mode too).
  final bool fixedInk;
  const YmBtn(this.label,
      {super.key,
      this.onTap,
      this.kind = YmBtnKind.ink,
      this.small = false,
      this.block = false,
      this.busy = false,
      this.icon,
      this.emoji,
      this.fixedInk = false});

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    var (bg, fg) = switch (kind) {
      YmBtnKind.ink => (p.ink, p.surface),
      YmBtnKind.accent => (p.accent, p.onAccent),
      YmBtnKind.sos => (p.sos, p.onSos),
      YmBtnKind.ok => (p.ok, Colors.white),
      YmBtnKind.blue => (p.blue, Colors.white),
      YmBtnKind.ghost => (Colors.transparent, p.ink),
      YmBtnKind.light => (Colors.transparent, YmColors.welcomeText),
    };
    if (fixedInk) (bg, fg) = (YmPalette.light.ink, Colors.white);
    final border = switch (kind) {
      YmBtnKind.ghost => BorderSide(color: p.line, width: 1.5),
      YmBtnKind.light => const BorderSide(color: YmColors.welcomeLine, width: 1.5),
      _ => BorderSide.none,
    };
    final disabled = onTap == null || busy;
    final content = busy
        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (emoji != null) ...[Text(emoji!, style: TextStyle(fontSize: small ? 13 : 15)), const SizedBox(width: 6)],
            if (icon != null) ...[Icon(icon, size: small ? 16 : 18, color: fg), const SizedBox(width: 6)],
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: small ? 13 : 15, color: fg)),
            ),
          ]);
    final btn = AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: disabled && !busy ? .45 : 1,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: border), // pill buttons, as on electrogarage.az
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: disabled
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: Padding(
            padding: small
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: block ? Center(heightFactor: 1, child: content) : content,
          ),
        ),
      ),
    );
    return block ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

// ───────────────────────────── Chips, tags, pills ─────────────────────────────

/// Demo `.chip`: soft pill with border; selected = amber.
class YmChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final VoidCallback? onRemove;
  const YmChip(
      {super.key, required this.label, required this.selected, required this.onTap, this.icon, this.onRemove});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final fg = selected ? p.onAccent : p.ink;
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.accent : p.soft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? p.accent : p.line, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 5)],
            Flexible(
              child: Text(label,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
            ),
            if (onRemove != null) ...[
              const SizedBox(width: 6),
              GestureDetector(
                  onTap: onRemove, child: Icon(Icons.close_rounded, size: 15, color: fg.withValues(alpha: .7))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Horizontally scrolling chips row, bleeding to the screen edges.
class YmChipBar extends StatelessWidget {
  final List<Widget> chips;
  final double gutter;
  const YmChipBar({super.key, required this.chips, this.gutter = YmSpace.page});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: gutter),
          itemCount: chips.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(child: chips[i]),
        ),
      );
}

/// Single choice rendered as a wrap of chips (demo uses chips for this).
class YmSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const YmSegmented({super.key, required this.options, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    // Up to 4 in one row, otherwise rows of 3.
    final per = options.length <= 4 ? options.length : 3;
    final rows = <List<(T, String)>>[
      for (var i = 0; i < options.length; i += per) options.sublist(i, (i + per).clamp(0, options.length)),
    ];
    Widget seg((T, String) o) {
      final on = o.$1 == value;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(o.$1);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 42,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: on ? p.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(o.$2,
                  maxLines: 1,
                  style: TextStyle(fontSize: 14.5, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? p.onAccent : p.ink)),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
      child: Column(children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: 4),
          Row(children: [
            for (final (j, o) in r.indexed) ...[if (j > 0) const SizedBox(width: 4), seg(o)],
            // Keep widths equal on a short last row.
            for (var k = r.length; k < per; k++) ...[const SizedBox(width: 4), const Expanded(child: SizedBox())],
          ]),
        ],
      ]),
    );
  }
}

/// Demo `.tag`: small bordered pill.
class YmTag extends StatelessWidget {
  final String text;
  final Color? color;
  const YmTag(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
            color: context.ym.soft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color ?? context.ym.line)),
        child: Text(text,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color ?? context.ym.ink,
                fontFeatures: const [FontFeature.tabularFigures()])),
      );
}

enum YmPillKind { vip, chk, free, busy, ink, sos, blue }

/// Demo `.pill`: uppercase status badge (VIP / ✓ / free / busy / mine).
class YmStatusPill extends StatelessWidget {
  final String text;
  final YmPillKind kind;
  const YmStatusPill(this.text, {super.key, this.kind = YmPillKind.ink});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final (bg, fg, br) = switch (kind) {
      YmPillKind.vip => (p.accent, p.onAccent, null),
      YmPillKind.chk => (p.ok, Colors.white, null),
      YmPillKind.free => (p.ok.withValues(alpha: .16), p.ok, null),
      YmPillKind.busy => (p.soft, p.muted, p.line),
      YmPillKind.ink => (p.ink, p.surface, null),
      YmPillKind.sos => (p.sos, p.onSos, null),
      YmPillKind.blue => (p.blue, Colors.white, null),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(6), border: br == null ? null : Border.all(color: br)),
      child: Text(context.upper(text),
          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .6, color: fg)),
    );
  }
}

enum YmTone { neutral, success, danger, warn, info, accent }

Color ymToneColor(BuildContext context, YmTone t) => switch (t) {
      YmTone.success => context.ym.ok,
      YmTone.danger => context.ym.sos,
      YmTone.warn => YmColors.warn,
      YmTone.info => context.ym.blue,
      YmTone.accent => context.ym.accent,
      YmTone.neutral => context.muted,
    };

/// Dot + label status line.
class YmPill extends StatelessWidget {
  final String text;
  final YmTone tone;
  const YmPill(this.text, {super.key, this.tone = YmTone.neutral});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        YmDot(ymToneColor(context, tone), size: 8),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 12.5, color: context.muted)),
      ]);
}

/// Small badge mapped onto demo pills/tags.
class YmBadge extends StatelessWidget {
  final String text;
  final IconData? icon;
  final YmTone tone;
  const YmBadge(this.text, {super.key, this.icon, this.tone = YmTone.neutral});
  @override
  Widget build(BuildContext context) => switch (tone) {
        YmTone.success => YmStatusPill('✓ $text', kind: YmPillKind.chk),
        YmTone.accent => YmStatusPill(text, kind: YmPillKind.vip),
        YmTone.danger => YmStatusPill(text, kind: YmPillKind.sos),
        YmTone.warn => YmStatusPill(text, kind: YmPillKind.busy),
        _ => YmTag(text),
      };
}

class YmMeta extends StatelessWidget {
  final List<String?> parts;
  final TextStyle? style;
  const YmMeta(this.parts, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Text(
        parts.whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style ?? TextStyle(fontSize: 13, color: context.muted),
      );
}

class YmDot extends StatelessWidget {
  final Color color;
  final double size;
  const YmDot(this.color, {super.key, this.size = 8});
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// Rounded icon tile (demo `.truck-ic` / `.ri`).
class YmLeadingIcon extends StatelessWidget {
  final IconData? icon;
  final String? emoji;
  final Color? color;
  final double size;
  const YmLeadingIcon(this.icon, {super.key, this.color, this.size = 46}) : emoji = null;
  const YmLeadingIcon.emoji(this.emoji, {super.key, this.color, this.size = 52}) : icon = null;
  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c != null ? Color.alphaBlend(c.withValues(alpha: .14), context.ym.surface) : context.ym.soft,
        borderRadius: BorderRadius.circular(size * .27),
      ),
      alignment: Alignment.center,
      child: emoji != null
          ? Text(emoji!, style: TextStyle(fontSize: size * .5))
          : Icon(icon, color: c ?? context.ym.ink, size: size * .56),
    );
  }
}

/// White text on a dark fade at the bottom of a photo (price).
class PhotoCaption extends StatelessWidget {
  final String text;
  final double size;
  final IconData? icon;
  const PhotoCaption(this.text, {super.key, this.size = 18, this.icon});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          padding: EdgeInsets.fromLTRB(size * .45, size * 1.1, size * .45, size * .35),
          decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xC8000000)])),
          child: Row(children: [
            Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: ymDisplay(context, size, color: Colors.white))),
            if (icon != null) Icon(icon, size: size * .85, color: Colors.white),
          ]),
        ),
      );
}

class YmAvatar extends StatelessWidget {
  final String name;
  final double radius;
  final String? url;
  const YmAvatar(this.name, {super.key, this.radius = 22, this.url});
  static String initials(String name) {
    final w = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
    if (w.isEmpty) return '?';
    return w.take(2).map((e) => e.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: context.ym.soft,
        foregroundImage: url != null && url!.startsWith('http') ? CachedNetworkImageProvider(url!, maxWidth: (radius * 6).round()) : null,
        child: Text(initials(name),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: radius * .7, color: context.ym.ink)),
      );
}

class Stars extends StatelessWidget {
  final double v;
  const Stars(this.v, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text('★ ${v.toStringAsFixed(1)}', style: TextStyle(fontSize: 13, color: context.muted));
}

class YmStat extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  const YmStat(this.value, this.label, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: ymDisplay(context, 30, color: color)),
          const SizedBox(height: 4),
          Text(label, style: context.text.bodySmall),
        ],
      );
}

// ───────────────────────────── Grouped lists ─────────────────────────────

class YmCaption extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const YmCaption(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, YmSpace.md, 2, YmSpace.sm),
        child: Row(children: [Expanded(child: YmLbl(text)), if (trailing != null) trailing!]),
      );
}

/// Card with hairline-separated rows; optional lbl caption above.
class YmSection extends StatelessWidget {
  final String? title;
  final String? footer;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsets? padding;
  const YmSection({super.key, this.title, this.footer, this.trailing, required this.children, this.padding});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) items.add(Divider(color: context.ym.line, indent: 14, endIndent: 14));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (title != null) YmCaption(title!, trailing: trailing) else const SizedBox(height: YmSpace.sm),
      Material(
        color: context.ym.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YmRadii.lg), side: BorderSide(color: context.ym.line)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items),
        ),
      ),
      if (footer != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 0), child: Text(footer!, style: context.text.bodySmall)),
    ]);
  }
}

class YmRow extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final String? value;
  final VoidCallback? onTap;
  final bool destructive;
  final bool chevron;
  const YmRow({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.value,
    this.onTap,
    this.destructive = false,
    bool? chevron,
  }) : chevron = chevron ?? (onTap != null && trailing == null);

  @override
  Widget build(BuildContext context) {
    final fg = destructive ? context.ym.sos : context.ym.ink;
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            if (leading == null && icon != null) ...[Icon(icon, size: 21, color: fg), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: fg)),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: context.muted)),
                ],
              ]),
            ),
            if (value != null) ...[
              const SizedBox(width: 8),
              Text(value!, style: TextStyle(fontSize: 14, color: context.muted, fontWeight: FontWeight.w500)),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: context.muted)
            ],
          ]),
        ),
      ),
    );
  }
}

class YmSwitchRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const YmSwitchRow(
      {super.key, this.icon, required this.title, this.subtitle, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => YmRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged(!value),
        chevron: false,
        trailing: Switch(value: value, onChanged: onChanged),
      );
}

// ───────────────────────────── Inputs ─────────────────────────────

/// Demo `.field`: lbl + input.
class YmField extends StatelessWidget {
  final String hint;
  final String? label;
  final TextEditingController? ctrl;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final Widget? prefix;
  final Widget? suffix;
  final bool obscure;
  final bool enabled;
  final bool autofocus;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? formatters;
  final Iterable<String>? autofill;
  const YmField({
    super.key,
    required this.hint,
    this.label,
    this.ctrl,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboard,
    this.action,
    this.prefix,
    this.suffix,
    this.obscure = false,
    this.enabled = true,
    this.autofocus = false,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.formatters,
    this.autofill,
  });

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: ctrl,
      maxLines: obscure ? 1 : maxLines,
      minLines: minLines,
      keyboardType: keyboard,
      textInputAction: action,
      obscureText: obscure,
      enabled: enabled,
      autofocus: autofocus,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      inputFormatters: [
        if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
        ...?formatters,
      ],
      autofillHints: autofill,
      textCapitalization: keyboard == null || keyboard == TextInputType.text
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(hintText: hint, prefixIcon: prefix, suffixIcon: suffix),
    );
    if (label == null) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      YmLbl(label!),
      const SizedBox(height: 6),
      field,
    ]);
  }
}

/// Phone input with fixed +994 prefix (demo `.phonein`).
class YmPhoneField extends StatelessWidget {
  final String label;
  final TextEditingController ctrl;
  final ValueChanged<String>? onSubmitted;
  const YmPhoneField({super.key, required this.label, required this.ctrl, this.onSubmitted});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(label),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d ]')),
            LengthLimitingTextInputFormatter(13)
          ],
          onSubmitted: onSubmitted,
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            hintText: '50 000 00 00',
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 12, right: 6),
              child: Text('+994', style: TextStyle(fontWeight: FontWeight.w600, color: context.muted, fontSize: 15)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
          ),
        ),
      ]);
}

/// Step progress (demo `.prog`).
class YmProgress extends StatelessWidget {
  final int total, done;
  const YmProgress({super.key, required this.total, required this.done});
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                  color: i < done ? context.ym.accent : context.ym.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
        ],
      ]);
}

/// Selectable role card (demo `.role`).
class YmRoleCard extends StatelessWidget {
  final String emoji, title, subtitle;
  final bool selected;
  final VoidCallback onTap;
  const YmRoleCard(
      {super.key,
      required this.emoji,
      required this.title,
      required this.subtitle,
      required this.selected,
      required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? Color.alphaBlend(p.accent.withValues(alpha: .09), p.surface) : p.surface,
          borderRadius: BorderRadius.circular(YmRadii.lg),
          border: Border.all(color: selected ? p.accent : p.line, width: selected ? 2.5 : 1.5),
        ),
        child: Row(children: [
          YmLeadingIcon.emoji(emoji),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 13, color: p.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Radio-style option row (demo `.opt`).
class YmOpt extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  const YmOpt({super.key, required this.title, this.subtitle, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? Color.alphaBlend(p.accent.withValues(alpha: .12), p.soft) : p.soft,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: selected ? p.accent : p.line, width: selected ? 2 : 1.5),
        ),
        child: Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 20,
            height: 20,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? p.accent : p.line, width: selected ? 6 : 2)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              if (subtitle != null) Text(subtitle!, style: TextStyle(fontSize: 12.5, color: p.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────────── Motion ─────────────────────────────

/// Entrance: fades in and slides up once, [index] staggers list items.
/// Respects the system "reduce motion" setting.
class YmAppear extends StatefulWidget {
  final Widget child;
  final int index;
  final double dy;
  const YmAppear({super.key, required this.child, this.index = 0, this.dy = 18});
  @override
  State<YmAppear> createState() => _YmAppearState();
}

class _YmAppearState extends State<YmAppear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: 45 * widget.index.clamp(0, 8));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, widget.dy * (1 - _a.value)), child: child),
      ),
    );
  }
}

/// Number that rolls up / down when it changes (votes, counters).
class YmCount extends StatelessWidget {
  final int value;
  final TextStyle? style;
  const YmCount(this.value, {super.key, this.style});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (w, a) {
          final up = (w.key as ValueKey<int>).value >= value;
          return ClipRect(
            child: SlideTransition(
              position: Tween(begin: Offset(0, up ? .6 : -.6), end: Offset.zero).animate(a),
              child: FadeTransition(opacity: a, child: w),
            ),
          );
        },
        child: Text('$value', key: ValueKey(value), style: style),
      );
}

/// Soft breathing glow behind a child (live / "searching" states).
class YmPulse extends StatefulWidget {
  final Widget child;
  final Color color;
  final double size;
  const YmPulse({super.key, required this.child, required this.color, this.size = 56});
  @override
  State<YmPulse> createState() => _YmPulseState();
}

class _YmPulseState extends State<YmPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size * 1.7,
        height: widget.size * 1.7,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Stack(alignment: Alignment.center, children: [
            for (final k in const [0.0, .5])
              Builder(builder: (_) {
                final v = (_c.value + k) % 1;
                return Container(
                  width: widget.size * (1 + .7 * v),
                  height: widget.size * (1 + .7 * v),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: .28 * (1 - v))),
                );
              }),
            child!,
          ]),
          child: widget.child,
        ),
      );
}

// ───────────────────────────── States ─────────────────────────────

class YmEmpty extends StatelessWidget {
  final String text;
  final String? subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  const YmEmpty(this.text,
      {super.key, this.subtitle, this.icon = Icons.inbox_outlined, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: YmSpace.xl, vertical: YmSpace.xxl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 36, color: context.muted),
          const SizedBox(height: YmSpace.md),
          Text(text, textAlign: TextAlign.center, style: context.text.titleMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, textAlign: TextAlign.center, style: context.text.bodySmall),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: YmSpace.lg),
            YmBtn(actionLabel!, kind: YmBtnKind.accent, onTap: onAction),
          ],
        ]),
      );
}

class YmSkeleton extends StatefulWidget {
  final double height;
  const YmSkeleton({super.key, this.height = 72});
  @override
  State<YmSkeleton> createState() => _YmSkeletonState();
}

class _YmSkeletonState extends State<YmSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: .45, end: 1.0).animate(_c),
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
              color: context.ym.surface,
              border: Border.all(color: context.ym.line),
              borderRadius: BorderRadius.circular(YmRadii.lg)),
        ),
      );
}

/// Banner-like notice (demo `.banner`): surface card, colored left bar.
class YmNotice extends StatelessWidget {
  final String text;
  final YmTone tone;
  final IconData? icon;
  const YmNotice(this.text, {super.key, this.tone = YmTone.danger, this.icon});
  @override
  Widget build(BuildContext context) {
    if (tone == YmTone.neutral) return YmNote(text);
    final c = ymToneColor(context, tone);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.ym.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.ym.line),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 5, color: c),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: 8)],
                Expanded(
                    child:
                        Text(text, style: const TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w500))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class YmSpinner extends StatelessWidget {
  final Color? color;
  final double size;
  const YmSpinner({super.key, this.color, this.size = 20});
  @override
  Widget build(BuildContext context) => SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
          strokeWidth: 2.2, color: color ?? IconTheme.of(context).color ?? context.ym.accent));
}

/// Price summary (demo `.price-box`).
class YmPriceBox extends StatelessWidget {
  final String label, value;
  const YmPriceBox({super.key, required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.ym.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          YmLbl(label),
          const Spacer(),
          Text(value, style: ymDisplay(context, 32)),
        ]),
      );
}

// ───────────────────────────── SOS ─────────────────────────────

/// Map FAB (demo `.fab`): 88px red disc, white ring, "SOS" + caption.
class SosButton extends StatefulWidget {
  final VoidCallback onTap;
  final double size;
  final bool enabled;
  final String label;
  final String? caption;
  const SosButton(
      {super.key, required this.onTap, this.size = 88, this.enabled = true, this.label = 'SOS', this.caption});
  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final s = widget.size;
    return Semantics(
      button: true,
      label: 'SOS',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.enabled
            ? () {
                HapticFeedback.heavyImpact();
                widget.onTap();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? .95 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              color: p.sos,
              shape: BoxShape.circle,
              border: Border.all(color: p.surface, width: 4),
              boxShadow: [BoxShadow(color: p.sos.withValues(alpha: .45), blurRadius: 22, offset: const Offset(0, 8))],
            ),
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.label,
                  style: TextStyle(
                      fontFamily: YmFonts.display,
                      fontSize: s * .32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      height: 1,
                      color: p.onSos)),
              if (widget.caption != null)
                Text(widget.caption!,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .5, color: p.onSos)),
            ]),
          ),
        ),
      ),
    );
  }
}

class YmRoundAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  const YmRoundAction({super.key, required this.icon, this.onTap, this.tooltip});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: context.ym.ink,
          foregroundColor: context.ym.surface,
          minimumSize: const Size(40, 40),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YmRadii.sm)),
        ),
        icon: Icon(icon, size: 18),
      );
}

/// Map tool (demo `.maptool button`): 46px rounded square.
class YmMapButton extends StatelessWidget {
  final IconData? icon;
  final String? glyph;
  final VoidCallback onTap;
  final String? tooltip;
  const YmMapButton({super.key, this.icon, this.glyph, required this.onTap, this.tooltip});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip ?? '',
        child: Material(
          color: context.ym.surface,
          elevation: 6,
          shadowColor: Colors.black38,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: SizedBox(
              width: 46,
              height: 46,
              child: Center(
                child: glyph != null
                    ? Text(glyph!, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: context.ym.ink))
                    : Icon(icon, size: 22),
              ),
            ),
          ),
        ),
      );
}

// ───────────────────────────── Sheets & dialogs ─────────────────────────────

/// Demo sheet: grab handle, radius 22, scrim. [child] provides content.
Future<T?> showYmSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .9),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(color: ctx.ym.line, borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 8),
            Flexible(child: child),
          ]),
        ),
      ),
    );

/// Standard sheet body: padding 18, gap 13, scrollable.
class YmSheetBody extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const YmSheetBody({super.key, required this.children, this.gap = 13});
  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(SizedBox(height: gap));
      items.add(children[i]);
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(18, 4, 18, 20 + MediaQuery.of(context).padding.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Shows sheet content as a full page (deep links / notifications).
class YmSheetPage extends StatelessWidget {
  final Widget child;
  final List<Widget>? actions;
  const YmSheetPage({super.key, required this.child, this.actions});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.ym.surface,
        appBar: AppBar(backgroundColor: context.ym.surface, actions: actions),
        body: child,
      );
}

void ymToast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(milliseconds: 2800)));
}

Future<bool> ymConfirm(BuildContext context,
    {required String title,
    String? body,
    required String confirm,
    required String cancel,
    bool destructive = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(cancel)),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          style: TextButton.styleFrom(foregroundColor: destructive ? c.ym.sos : null),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> ymPrompt(BuildContext context,
    {required String title,
    String? hint,
    required String confirm,
    required String cancel,
    TextInputType? keyboard}) async {
  final r = await showDialog<String>(
    context: context,
    builder: (d) => _PromptDialog(title: title, hint: hint, confirm: confirm, cancel: cancel, keyboard: keyboard),
  );
  return (r == null || r.isEmpty) ? null : r;
}

/// Owns its text controller, so it is disposed only once the dialog has
/// finished closing (disposing it right after pop crashed mid-animation).
class _PromptDialog extends StatefulWidget {
  final String title, confirm, cancel;
  final String? hint;
  final TextInputType? keyboard;
  const _PromptDialog({required this.title, required this.confirm, required this.cancel, this.hint, this.keyboard});
  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: YmField(hint: widget.hint ?? '', ctrl: _c, keyboard: widget.keyboard, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, _c.text.trim().isEmpty ? null : _c.text.trim()),
            child: Text(widget.confirm),
          ),
        ],
      );
}

/// Big tap target for a main filter (selected = accent fill); square or a wide row.
class YmBigTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? sub;
  final bool selected, square;
  final double height;
  final VoidCallback onTap;
  const YmBigTile({super.key, required this.icon, required this.label, this.sub, required this.selected, this.square = false, this.height = 60, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final fg = selected ? p.onAccent : p.ink;
    final body = square
        ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: sub == null ? 26 : 34, color: fg),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg)),
              ),
            ),
            if (sub != null) Text(sub!, style: TextStyle(fontSize: 12, color: selected ? fg : p.muted)),
          ])
        : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 24, color: fg),
            const SizedBox(width: 8),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg))),
            if (sub != null) Text('  $sub', style: TextStyle(fontSize: 12, color: selected ? fg : p.muted)),
          ]);
    final tile = Material(
      color: selected ? p.accent : p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? p.accent : p.line, width: 1.5),
      ),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16), child: body),
    );
    return square
        ? LayoutBuilder(builder: (_, c) => c.hasBoundedHeight ? tile : AspectRatio(aspectRatio: 1, child: tile))
        : SizedBox(height: height, child: tile);
  }
}

/// Network photo cached on disk and decoded at the size it is shown
/// (a 1600px upload in an 84px thumbnail no longer costs 10 MB of memory).
class YmNetImage extends StatelessWidget {
  final String url;
  final double? width, height;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final Widget? placeholder;
  const YmNetImage(this.url, {super.key, this.width, this.height, this.fit, this.errorBuilder, this.placeholder});

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, c) {
      final w = width ?? (c.hasBoundedWidth ? c.maxWidth : null);
      final px = w == null ? 1600 : (w * dpr).round().clamp(64, 1600);
      return CachedNetworkImage(
        imageUrl: url,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: px,
        fadeInDuration: const Duration(milliseconds: 120),
        placeholder: (_, __) => placeholder ?? ColoredBox(color: context.ym.soft),
        errorWidget: (ctx, _, e) => errorBuilder?.call(ctx, e, null) ?? const SizedBox.shrink(),
      );
    });
  }
}
