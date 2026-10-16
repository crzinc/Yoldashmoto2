import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import 'config.dart';
import 'theme.dart';

/// Base map used across screens: themed tiles + attribution.
class YmMap extends StatelessWidget {
  final MapController? controller;
  final LatLng center;
  final double zoom;
  final List<Widget> layers;
  final bool interactive;
  final void Function(TapPosition, LatLng)? onTap;
  const YmMap({
    super.key,
    this.controller,
    required this.center,
    this.zoom = 14,
    this.layers = const [],
    this.interactive = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: center,
        initialZoom: zoom,
        minZoom: 4,
        maxZoom: 19,
        backgroundColor: context.ym.bg,
        onTap: onTap,
        interactionOptions: InteractionOptions(
          flags: interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        ..._baseLayers(dark),
        ...layers,
        RichAttributionWidget(
          alignment: AttributionAlignment.bottomLeft,
          showFlutterMapAttribution: false,
          attributions: [
            if (AppConfig.mapTilerKey.isNotEmpty) const TextSourceAttribution('MapTiler'),
            const TextSourceAttribution('OpenStreetMap contributors'),
            if (dark && AppConfig.mapTilerKey.isEmpty) const TextSourceAttribution('Esri'),
          ],
        ),
      ],
    );
  }
}

/// Base tiles. Production: MapTiler (MAPTILER_KEY). Without a key the
/// public OSM / Esri servers are used — development only, their usage
/// policies forbid app traffic at scale.
List<Widget> _baseLayers(bool dark) {
  TileLayer layer(String url, {int maxNative = 19}) => TileLayer(
        urlTemplate: url,
        userAgentPackageName: 'app.yoldashmoto',
        maxNativeZoom: maxNative,
        tileProvider: CancellableNetworkTileProvider(),
      );
  final key = AppConfig.mapTilerKey;
  if (key.isNotEmpty) {
    final style = dark ? 'streets-v2-dark' : 'streets-v2';
    return [layer('https://api.maptiler.com/maps/$style/256/{z}/{x}/{y}.png?key=$key', maxNative: 20)];
  }
  if (!dark) return [layer('https://tile.openstreetmap.org/{z}/{x}/{y}.png')];
  return [
    layer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
        maxNative: 16),
    layer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
        maxNative: 16),
  ];
}

/// My position (demo `.mk-me`): blue dot + soft halo.
class MePuck extends StatelessWidget {
  const MePuck({super.key});
  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: context.ym.blue.withValues(alpha: .18), shape: BoxShape.circle),
        ),
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: context.ym.blue,
            shape: BoxShape.circle,
            border: Border.all(color: context.ym.surface, width: 3),
          ),
        ),
      ]);
}

/// SOS marker (demo `.mk-sos` + `.mk-halo`): red disc, "!", pulsing halo.
class SosPin extends StatefulWidget {
  final bool selected;
  const SosPin({super.key, this.selected = false});
  @override
  State<SosPin> createState() => _SosPinState();
}

class _SosPinState extends State<SosPin> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final r = widget.selected ? 40.0 : 34.0;
    return AnimatedBuilder(
      animation: c,
      builder: (_, __) => Stack(alignment: Alignment.center, children: [
        Container(
          width: 44 * (.8 + 1.1 * c.value),
          height: 44 * (.8 + 1.1 * c.value),
          decoration: BoxDecoration(color: p.sos.withValues(alpha: .45 * (1 - c.value)), shape: BoxShape.circle),
        ),
        Container(
          width: r,
          height: r,
          decoration: BoxDecoration(color: p.sos, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 3)),
          alignment: Alignment.center,
          child: const Text('!', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, height: 1)),
        ),
      ]),
    );
  }
}

/// Mechanic marker (demo `.mk-master`): white rounded square, ink border, 🔧.
class MasterPin extends StatelessWidget {
  final bool selected;
  const MasterPin({super.key, this.selected = false});
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: selected ? 36 : 30,
        height: selected ? 36 : 30,
        decoration: BoxDecoration(
          color: selected ? context.ym.accent : context.ym.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: context.ym.ink, width: 2),
        ),
        alignment: Alignment.center,
        child: const Text('🔧', style: TextStyle(fontSize: 14, height: 1)),
      );
}

/// Tow marker (demo `.mk-tow`): blue rounded rect, 🚛; dimmed when busy.
class TowPin extends StatelessWidget {
  final bool free, selected;
  const TowPin({super.key, this.free = true, this.selected = false});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: free ? 1 : .55,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: selected ? 40 : 34,
          height: selected ? 32 : 28,
          decoration: BoxDecoration(
            color: context.ym.blue,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? context.ym.accent : context.ym.surface, width: 2.5),
          ),
          alignment: Alignment.center,
          child: const Text('🚛', style: TextStyle(fontSize: 14, height: 1)),
        ),
      );
}

/// Moving mechanic (order tracking): ink disc with 🏍️.
class ProviderPin extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final bool dim;
  const ProviderPin({super.key, required this.icon, this.selected = false, this.dim = false});
  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
            color: context.ym.ink, shape: BoxShape.circle, border: Border.all(color: context.ym.surface, width: 2.5)),
        alignment: Alignment.center,
        child: const Text('🏍️', style: TextStyle(fontSize: 15, height: 1)),
      );
}

/// Simple destination pin.
class DestPin extends StatelessWidget {
  final Color? color;
  const DestPin({super.key, this.color});
  @override
  Widget build(BuildContext context) => Icon(Icons.location_on_rounded,
      size: 40, color: color ?? context.ym.sos, shadows: const [Shadow(color: Colors.black38, blurRadius: 6)]);
}
