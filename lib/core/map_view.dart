import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';
import 'config.dart';
import 'map_style.dart';
import 'maps_loader.dart';
import 'theme.dart';

// The app works with latlong2 [LatLng] everywhere; Google types stay here.
gm.LatLng _g(LatLng p) => gm.LatLng(p.latitude, p.longitude);
LatLng _l(gm.LatLng p) => LatLng(p.latitude, p.longitude);

/// Google Maps runs on Android and iOS once the platform key is set
/// (without it the Android SDK crashes on start), and on web once the JS
/// API has loaded. Elsewhere — tests, desktop — [YmMap] shows a placeholder.
bool get googleMapsReady {
  if (kIsWeb) return webMapsLoaded;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => AppConfig.mapsAndroidKey.isNotEmpty,
    TargetPlatform.iOS => AppConfig.mapsIosKey.isNotEmpty,
    _ => false,
  };
}

/// Pin on the map. [pin] is any widget; it is rendered once to a bitmap
/// per [look] (+ theme), so give visually different pins different looks.
class YmMarker {
  final String id;
  final LatLng point;
  final String look;
  final Widget pin;
  final Size size;

  /// Point of the pin that sits on [point], in fractions of [size].
  final Offset anchor;
  final int z;
  final VoidCallback? onTap;
  const YmMarker({
    required this.id,
    required this.point,
    required this.look,
    required this.pin,
    this.size = const Size(40, 40),
    this.anchor = const Offset(.5, .5),
    this.z = 0,
    this.onTap,
  });
}

class YmCircle {
  final String id;
  final LatLng center;
  final double radiusM;
  final Color fill, stroke;
  final int strokeWidth;
  const YmCircle(
      {required this.id,
      required this.center,
      required this.radiusM,
      required this.fill,
      required this.stroke,
      this.strokeWidth = 2});
}

class YmPolyline {
  final String id;
  final List<LatLng> points;
  final Color color;
  final int width;
  const YmPolyline({required this.id, required this.points, required this.color, this.width = 4});
}

/// Camera handle for [YmMap]: last known center / zoom and animated moves.
/// Moves requested before the map is created are applied on creation.
class YmMapController {
  gm.GoogleMapController? _map;
  LatLng? _center;
  double? _zoom;
  bool _pending = false;

  LatLng? get center => _center;
  double get zoom => _zoom ?? 14;

  Future<void> move(LatLng p, [double? zoom]) async {
    _center = p;
    if (zoom != null) _zoom = zoom;
    final m = _map;
    if (m == null) {
      _pending = true;
      return;
    }
    try {
      await m.animateCamera(gm.CameraUpdate.newLatLngZoom(_g(p), this.zoom));
    } catch (_) {}
  }

  void _attach(gm.GoogleMapController m) {
    _map = m;
    if (_pending && _center != null) {
      _pending = false;
      unawaited(m.moveCamera(gm.CameraUpdate.newLatLngZoom(_g(_center!), zoom)).catchError((_) {}));
    }
  }
}

/// Base map used across screens: Google Maps with the app's light / night
/// style, custom pins, no native controls (screens draw their own).
class YmMap extends StatefulWidget {
  final YmMapController? controller;
  final LatLng center;
  final double zoom;
  final List<YmMarker> markers;
  final List<YmCircle> circles;
  final List<YmPolyline> polylines;
  final bool interactive;
  final EdgeInsets padding;
  final ValueChanged<LatLng>? onTap;
  final VoidCallback? onCameraMoveStarted;

  /// Camera stopped (after a gesture or an animated move); new center.
  final ValueChanged<LatLng>? onCameraIdle;
  const YmMap({
    super.key,
    this.controller,
    required this.center,
    this.zoom = 14,
    this.markers = const [],
    this.circles = const [],
    this.polylines = const [],
    this.interactive = true,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.onCameraMoveStarted,
    this.onCameraIdle,
  });

  @override
  State<YmMap> createState() => _YmMapState();
}

class _YmMapState extends State<YmMap> {
  late final YmMapController ctl = widget.controller ?? YmMapController();

  @override
  void initState() {
    super.initState();
    ctl._center ??= widget.center;
    ctl._zoom ??= widget.zoom;
  }

  @override
  void dispose() {
    ctl._map = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    if (!googleMapsReady) return _MapPlaceholder(color: p.bg);
    final dark = context.isDark;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final theme = Theme.of(context);
    final markers = <gm.Marker>{};
    for (final m in widget.markers) {
      final icon = _PinBitmaps.get(m, dark: dark, dpr: dpr, theme: theme, onReady: () {
        if (mounted) setState(() {});
      });
      if (icon == null) continue; // drawn on the next frame
      markers.add(gm.Marker(
        markerId: gm.MarkerId(m.id),
        position: _g(m.point),
        icon: icon,
        anchor: m.anchor,
        zIndexInt: m.z,
        consumeTapEvents: m.onTap != null,
        onTap: m.onTap,
      ));
    }
    return ColoredBox(
      color: p.bg,
      child: gm.GoogleMap(
        initialCameraPosition: gm.CameraPosition(target: _g(ctl.center ?? widget.center), zoom: ctl.zoom),
        style: dark ? darkMapStyle : null,
        minMaxZoomPreference: const gm.MinMaxZoomPreference(4, 19),
        padding: widget.padding,
        markers: markers,
        circles: {
          for (final c in widget.circles)
            gm.Circle(
              circleId: gm.CircleId(c.id),
              center: _g(c.center),
              radius: c.radiusM,
              fillColor: c.fill,
              strokeColor: c.stroke,
              strokeWidth: c.strokeWidth,
            ),
        },
        polylines: {
          for (final l in widget.polylines)
            gm.Polyline(
              polylineId: gm.PolylineId(l.id),
              points: [for (final x in l.points) _g(x)],
              color: l.color,
              width: l.width,
            ),
        },
        // Panning a map inside a scrolling sheet must move the map.
        gestureRecognizers:
            widget.interactive ? {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())} : const {},
        scrollGesturesEnabled: widget.interactive,
        zoomGesturesEnabled: widget.interactive,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
        liteModeEnabled: !widget.interactive && defaultTargetPlatform == TargetPlatform.android,
        zoomControlsEnabled: false,
        myLocationButtonEnabled: false,
        mapToolbarEnabled: false,
        compassEnabled: false,
        buildingsEnabled: false,
        indoorViewEnabled: false,
        onMapCreated: ctl._attach,
        onTap: widget.onTap == null ? null : (x) => widget.onTap!(_l(x)),
        onCameraMoveStarted: widget.onCameraMoveStarted,
        onCameraMove: (c) {
          ctl._center = _l(c.target);
          ctl._zoom = c.zoom;
        },
        onCameraIdle: () {
          final c = ctl.center;
          if (c != null) widget.onCameraIdle?.call(c);
        },
      ),
    );
  }
}

/// Shown where Google Maps can't run (no key, tests, desktop).
class _MapPlaceholder extends StatelessWidget {
  final Color color;
  const _MapPlaceholder({required this.color});
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: color,
        child: Center(
          child: Icon(Icons.map_outlined, size: 40, color: context.muted.withValues(alpha: .5)),
        ),
      );
}

/// Pin widgets → marker bitmaps, cached per look / theme / pixel ratio.
class _PinBitmaps {
  static final _cache = <String, gm.BitmapDescriptor>{};
  static final _waiting = <String, List<VoidCallback>>{};

  static gm.BitmapDescriptor? get(YmMarker m,
      {required bool dark, required double dpr, required ThemeData theme, required VoidCallback onReady}) {
    final key = '${m.look}|$dark|$dpr';
    final hit = _cache[key];
    if (hit != null) return hit;
    final waiting = _waiting[key];
    if (waiting != null) {
      waiting.add(onReady);
      return null;
    }
    _waiting[key] = [onReady];
    unawaited(() async {
      try {
        final png = await renderPinPng(m.pin, m.size, dpr, theme);
        _cache[key] = gm.BitmapDescriptor.bytes(png, imagePixelRatio: dpr);
      } catch (e, st) {
        debugPrint('marker render failed: $e\n$st');
        _cache[key] = gm.BitmapDescriptor.defaultMarker;
      }
      for (final cb in _waiting.remove(key) ?? const <VoidCallback>[]) {
        cb();
      }
    }());
    return null;
  }
}

/// Lays out and paints [child] off screen, returns PNG bytes.
@visibleForTesting
Future<Uint8List> renderPinPng(Widget child, Size size, double dpr, ThemeData theme) async {
  final boundary = RenderRepaintBoundary();
  final view =
      WidgetsBinding.instance.platformDispatcher.implicitView ?? WidgetsBinding.instance.platformDispatcher.views.first;
  final renderView = RenderView(
    view: view,
    configuration: ViewConfiguration(logicalConstraints: BoxConstraints.tight(size), devicePixelRatio: dpr),
    child: RenderPositionedBox(alignment: Alignment.center, child: boundary),
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final build = BuildOwner(focusManager: FocusManager());
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: MediaQuery(
      data: MediaQueryData(size: size, devicePixelRatio: dpr),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Theme(
          data: theme,
          child: DefaultTextStyle(
            style: theme.textTheme.bodyMedium ?? const TextStyle(),
            child: SizedBox.fromSize(size: size, child: Center(child: child)),
          ),
        ),
      ),
    ),
  ).attachToRenderTree(build);
  build
    ..buildScope(root)
    ..finalizeTree();
  pipeline
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();
  final img = await boundary.toImage(pixelRatio: dpr);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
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

/// SOS marker (demo `.mk-sos` + `.mk-halo`): red disc, "!", halo.
/// Map markers are bitmaps, so the halo there is drawn still.
class SosPin extends StatelessWidget {
  final bool selected;
  const SosPin({super.key, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    final r = selected ? 40.0 : 34.0;
    return Stack(alignment: Alignment.center, children: [
      Container(
        width: r + 26,
        height: r + 26,
        decoration: BoxDecoration(color: p.sos.withValues(alpha: .22), shape: BoxShape.circle),
      ),
      Container(
        width: r,
        height: r,
        decoration: BoxDecoration(color: p.sos, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 3)),
        alignment: Alignment.center,
        child: const Text('!',
            style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, height: 1)),
      ),
    ]);
  }
}

/// Mechanic marker (demo `.mk-master`): white rounded square, ink border, 🔧.
class MasterPin extends StatelessWidget {
  final bool selected;
  const MasterPin({super.key, this.selected = false});
  @override
  Widget build(BuildContext context) => Container(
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
        child: Container(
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
  const ProviderPin({super.key});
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

/// Simple destination pin (tip at the bottom: anchor it with [destAnchor]).
class DestPin extends StatelessWidget {
  final Color? color;
  const DestPin({super.key, this.color});
  @override
  Widget build(BuildContext context) => Icon(Icons.location_on_rounded,
      size: 40, color: color ?? context.ym.sos, shadows: const [Shadow(color: Colors.black38, blurRadius: 6)]);
}

/// Anchor of [DestPin] drawn in a 44×44 marker: the icon's tip.
const destAnchor = Offset(.5, .88);
