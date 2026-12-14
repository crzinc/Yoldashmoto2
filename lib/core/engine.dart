import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';
import 'widgets.dart' show YmUpper;

/// The only "category" left in the app: what powers the bike. SOS, mechanic
/// calls and mechanic pages are matched by it (no more chain / tire / …).
const engines = ['petrol', 'electric'];

/// Engines a mechanic page serves. Pages saved before engine types (old
/// service categories only) serve both.
List<String> servedEngines(List<String> services) {
  final e = engines.where(services.contains).toList();
  return e.isEmpty ? engines : e;
}

bool servesEngine(List<String> services, String? engine) =>
    engine == null || !engines.contains(engine) || servedEngines(services).contains(engine);

/// Engine of an SOS / order; null for rows from before engine types.
String? engineOf(List<String> problems) {
  for (final p in problems) {
    if (engines.contains(p)) return p;
  }
  return null;
}

String engineEmoji(String? e) => switch (e) { 'electric' => '⚡', 'petrol' => '⛽', 'accident' => '🚨', _ => '🛠' };

/// Brand color of an engine type (amber fuel, electric blue).
Color engineColor(BuildContext context, String e) => e == 'electric' ? context.ym.blue : context.ym.accent;

/// Two big cards: ⛽ petrol / ⚡ electric. Single choice by default;
/// [multi] for a mechanic page (serves one or both).
class EnginePicker extends StatelessWidget {
  final Set<String> selected;
  final ValueChanged<String> onTap;
  final String Function(String) title;
  final String Function(String) subtitle;

  /// Selection color override (SOS form: red).
  final Color? tone;
  final bool multi;
  const EnginePicker({
    super.key,
    required this.selected,
    required this.onTap,
    required this.title,
    required this.subtitle,
    this.tone,
    this.multi = false,
  });

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final e in engines) ...[
            if (e != engines.first) const SizedBox(width: 10),
            Expanded(
              child: _EngineTile(
                engine: e,
                title: title(e),
                subtitle: subtitle(e),
                selected: selected.contains(e),
                color: tone ?? engineColor(context, e),
                multi: multi,
                onTap: () => onTap(e),
              ),
            ),
          ],
        ]),
      );
}

class _EngineTile extends StatefulWidget {
  final String engine, title, subtitle;
  final bool selected, multi;
  final Color color;
  final VoidCallback onTap;
  const _EngineTile({
    required this.engine,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.color,
    required this.multi,
    required this.onTap,
  });
  @override
  State<_EngineTile> createState() => _EngineTileState();
}

class _EngineTileState extends State<_EngineTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final c = widget.color;
    final on = widget.selected;
    return Semantics(
      button: true,
      selected: on,
      label: widget.title,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _down ? .96 : 1,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: on
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.alphaBlend(c.withValues(alpha: .22), p.surface), Color.alphaBlend(c.withValues(alpha: .06), p.surface)],
                    )
                  : null,
              color: on ? null : p.soft,
              border: Border.all(color: on ? c : p.line, width: on ? 2 : 1.5),
              boxShadow: on ? [BoxShadow(color: c.withValues(alpha: .28), blurRadius: 18, offset: const Offset(0, 8))] : const [],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                AnimatedScale(
                  scale: on ? 1.08 : 1,
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.elasticOut,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: on ? c : Color.alphaBlend(c.withValues(alpha: .14), p.surface),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: Text(engineEmoji(widget.engine), style: const TextStyle(fontSize: 22)),
                  ),
                ),
                const Spacer(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
                  child: on
                      ? Icon(widget.multi ? Icons.check_box_rounded : Icons.check_circle_rounded, key: const ValueKey(1), color: c, size: 24)
                      : Icon(widget.multi ? Icons.check_box_outline_blank_rounded : Icons.radio_button_unchecked_rounded,
                          key: const ValueKey(0), color: p.line, size: 24),
                ),
              ]),
              const SizedBox(height: 12),
              Text(context.upper(widget.title),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: YmFonts.display, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: .4, color: p.ink)),
              const SizedBox(height: 3),
              Text(widget.subtitle, style: TextStyle(fontSize: 12, color: p.muted, height: 1.3)),
            ]),
          ),
        ),
      ),
    );
  }
}
