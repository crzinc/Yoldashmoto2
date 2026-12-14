import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'theme.dart';

/// Vector art ported 1:1 from "Yoldaş Moto Demo.html".

/// Bike silhouettes: sport | naked | adv | scooter | moped.
String bikeSvg(String kind, String color, {String dark = '#2A2E33'}) {
  var w =
      '<g fill="none" stroke="$dark" stroke-width="11"><circle cx="62" cy="112" r="30"/><circle cx="208" cy="112" r="30"/></g><g fill="#9AA1A9"><circle cx="62" cy="112" r="7"/><circle cx="208" cy="112" r="7"/></g>';
  const open = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 270 150">';
  if (kind == 'scooter' || kind == 'moped') {
    w = w.replaceAll('r="30"', 'r="26"');
    return '$open$w<path d="M40 96 Q60 70 100 74 L150 78 Q160 100 186 98 L200 74 Q206 52 196 34 L186 34 Q194 60 176 82 L120 86 Q96 66 60 78 Z" fill="$color" stroke="rgba(0,0,0,.25)" stroke-width="2"/><path d="M66 70 Q90 56 128 64 L124 76 Q92 70 70 80 Z" fill="$dark"/><path d="M196 34 L176 22" stroke="$dark" stroke-width="6" stroke-linecap="round"/><path d="M196 36 L208 112" stroke="$dark" stroke-width="7"/>${kind == 'moped' ? '<rect x="42" y="38" width="44" height="34" rx="4" fill="#C9302C"/>' : ''}</svg>';
  }
  if (kind == 'adv') {
    return '$open$w<path d="M62 112 L110 80 L170 80 L208 112" stroke="$dark" stroke-width="7" fill="none"/><path d="M56 70 L100 60 L150 56 L196 40 L214 58 L186 84 L120 92 L80 90 Z" fill="$color" stroke="rgba(0,0,0,.25)" stroke-width="2"/><path d="M92 58 L146 52 L140 64 L96 68 Z" fill="$dark"/><path d="M196 40 L210 18 L224 22" stroke="$dark" stroke-width="6" fill="none" stroke-linecap="round"/><rect x="30" y="66" width="40" height="30" rx="5" fill="#3A3F45"/></svg>';
  }
  if (kind == 'naked') {
    return '$open$w<path d="M62 112 L112 84 L170 86 L208 112" stroke="$dark" stroke-width="7" fill="none"/><path d="M110 64 Q140 50 176 56 L190 74 L150 86 L118 84 Z" fill="$color" stroke="rgba(0,0,0,.25)" stroke-width="2"/><path d="M60 72 L114 66 L116 78 L66 86 Z" fill="$dark"/><rect x="118" y="80" width="40" height="24" rx="4" fill="#4A5058"/><path d="M188 60 L200 40 L214 42" stroke="$dark" stroke-width="6" fill="none" stroke-linecap="round"/><path d="M196 56 L208 112" stroke="$dark" stroke-width="7"/></svg>';
  }
  return '$open$w<path d="M62 112 L112 86 L172 88 L208 112" stroke="$dark" stroke-width="7" fill="none"/><path d="M50 78 L104 64 L150 58 L196 44 L226 76 L200 90 L130 96 L90 92 Z" fill="$color" stroke="rgba(0,0,0,.25)" stroke-width="2"/><path d="M60 72 L112 60 L118 70 L70 82 Z" fill="$dark"/><path d="M196 44 L212 34 L222 50" fill="#BFD8E8" stroke="$dark" stroke-width="2"/></svg>';
}

/// Listing palette (demo color picker).
const listingColors = ['#2B59C3', '#B3261E', '#1F1F1F', '#C8C8C4', '#3AA14B', '#E8A10C'];

String hexOf(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color colorOfHex(String? hex, {String seed = ''}) {
  final h = hex?.trim() ?? '';
  if (RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(h)) {
    return Color(int.parse(h.replaceAll('#', ''), radix: 16) | 0xFF000000);
  }
  final i = seed.codeUnits.fold<int>(0, (a, b) => a + b) % listingColors.length;
  return colorOfHex(listingColors[i]);
}

/// Listing type → silhouette.
String kindOfType(String type, {String seed = ''}) => switch (type) {
      'moped' => 'moped',
      'scooter' => 'scooter',
      _ => const ['sport', 'naked', 'adv'][seed.codeUnits.fold<int>(0, (a, b) => a + b) % 3],
    };

/// Tinted image box with the bike illustration (demo `.lcard .img`).
class BikeArt extends StatelessWidget {
  final String kind;
  final Color color;
  final double widthFactor;
  final String? darkStroke;
  const BikeArt({super.key, required this.kind, required this.color, this.widthFactor = .88, this.darkStroke});
  @override
  Widget build(BuildContext context) => Container(
        color: Color.alphaBlend(color.withValues(alpha: .16), context.ym.soft),
        alignment: Alignment.center,
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          child: SvgPicture.string(bikeSvg(kind, hexOf(color), dark: darkStroke ?? '#2A2E33')),
        ),
      );
}

/// Line icons from the demo tab bar / truck tile (24×24, stroke 2).
class YmGlyph extends StatelessWidget {
  final String name; // map | wrench | truck | forum | tag | user
  final double size;
  final Color? color;
  const YmGlyph(this.name, {super.key, this.size = 24, this.color});
  static const _paths = {
    'map': '<path d="M9 4 3 6v14l6-2 6 2 6-2V4l-6 2-6-2z"/><path d="M9 4v14M15 6v14"/>',
    'wrench':
        '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.5 2.5-2.4-.6-.6-2.4z"/>',
    'truck':
        '<path d="M2 16V8h9v8M11 11h5l4 4v1h-2"/><circle cx="6" cy="17" r="2"/><circle cx="16" cy="17" r="2"/><path d="M8 17h6M2 16h2"/>',
    'tag':
        '<path d="M20.6 13.4 13.4 20.6a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z"/><circle cx="8" cy="8" r="1.5"/>',
    'user': '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-4 4-6 8-6s7 2 8 6"/>',
    'forum': '<path d="M21 12a7 7 0 0 1-10.2 6.2L4 20l1.8-5.6A7 7 0 1 1 21 12z"/><path d="M9 11h6M9 14h4"/>',
  };
  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? context.ym.ink;
    final hex = hexOf(c);
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${_paths[name]}</svg>',
      width: size,
      height: size,
    );
  }
}

/// Blue-tinted truck tile (demo `.truck-ic`).
class TruckTile extends StatelessWidget {
  final double size;
  const TruckTile({super.key, this.size = 46});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: Color.alphaBlend(context.ym.blue.withValues(alpha: .14), context.ym.surface),
            borderRadius: BorderRadius.circular(12)),
        alignment: Alignment.center,
        child: YmGlyph('truck', size: size * .6, color: context.ym.blue),
      );
}
