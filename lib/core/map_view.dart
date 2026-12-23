import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart' show LatLng;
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

  /// Network photo drawn in the pin: it is loaded first, then [photoPin]
  /// draws the bitmap ([pin] when it cannot be loaded).
  final String? photo;
  final Widget Function(ui.Image)? photoPin;
  const YmMarker({
    required this.id,
    required this.point,
    required this.look,
    required this.pin,
    this.size = const Size(40, 40),
    this.anchor = const Offset(.5, .5),
    this.z = 0,
    this.onTap,
    this.photo,
    this.photoPin,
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
    if (!googleMapsReady) {
      // Keyless preview (no backend either): a drawn city with the pins,
      // so the demo and the store screenshots show what the map holds.
      return AppConfig.supabaseUrl.isEmpty && !_inTest ? _SketchMap(map: widget, ctl: ctl) : _MapPlaceholder(color: p.bg);
    }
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

bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Keyless demo map: Web-Mercator projection of [YmMap]'s pins, circles
/// and lines over a sketch of Baku's coast and main avenues.
class _SketchMap extends StatelessWidget {
  final YmMap map;
  final YmMapController ctl;
  const _SketchMap({required this.map, required this.ctl});

  static Offset _world(LatLng p, double z) {
    final scale = 256 * math.pow(2, z).toDouble();
    final x = (p.longitude + 180) / 360 * scale;
    final s = math.sin(p.latitude * math.pi / 180);
    final y = (.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * scale;
    return Offset(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final center = ctl.center ?? map.center;
    final z = ctl.zoom;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final c0 = _world(center, z);
      Offset at(LatLng p) => _world(p, z) - c0 + size.center(Offset.zero);
      final mPerPx = 156543.03392 * math.cos(center.latitude * math.pi / 180) / math.pow(2, z);
      final markers = [...map.markers]..sort((a, b) => a.z.compareTo(b.z));
      return ClipRect(
        child: Stack(children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _SketchPainter(
                at: at,
                dark: context.isDark,
                circles: [for (final c in map.circles) (at(c.center), c.radiusM / mPerPx, c.fill, c.stroke)],
                lines: [for (final l in map.polylines) ([for (final p in l.points) at(p)], l.color, l.width.toDouble())],
              ),
            ),
          ),
          for (final m in markers)
            Positioned(
              left: at(m.point).dx - m.size.width * m.anchor.dx,
              top: at(m.point).dy - m.size.height * m.anchor.dy,
              width: m.size.width,
              height: m.size.height,
              child: GestureDetector(onTap: m.onTap, child: Center(child: _SketchPin(m, key: ValueKey('${m.id}|${m.photo}')))),
            ),
        ]),
      );
    });
  }
}

/// A pin of the demo map: the photo replaces the plain pin once it is here.
class _SketchPin extends StatefulWidget {
  final YmMarker m;
  const _SketchPin(this.m, {super.key});
  @override
  State<_SketchPin> createState() => _SketchPinState();
}

class _SketchPinState extends State<_SketchPin> {
  ui.Image? _img;

  @override
  void initState() {
    super.initState();
    final m = widget.m;
    if (m.photo == null || m.photoPin == null) return;
    _photo(m.photo!).then((i) {
      if (!mounted) return i?.dispose();
      setState(() => _img = i);
    });
  }

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _img == null ? widget.m.pin : widget.m.photoPin!(_img!);
}

class _SketchPainter extends CustomPainter {
  final Offset Function(LatLng) at;
  final bool dark;
  final List<(Offset, double, Color, Color)> circles;
  final List<(List<Offset>, Color, double)> lines;
  _SketchPainter({required this.at, required this.dark, required this.circles, required this.lines});

  // Rough Baku bay coastline, west → east; the sea lies south of it.
  static const _coast = [
    LatLng(40.420, 49.700), LatLng(40.392, 49.790), LatLng(40.370, 49.822), LatLng(40.362, 49.842),
    LatLng(40.366, 49.858), LatLng(40.372, 49.872), LatLng(40.368, 49.890), LatLng(40.356, 49.912),
    LatLng(40.352, 49.945), LatLng(40.340, 50.000), LatLng(40.330, 50.100),
  ];
  static const _avenues = [
    [LatLng(40.371, 49.835), LatLng(40.385, 49.845), LatLng(40.403, 49.852), LatLng(40.420, 49.860), LatLng(40.450, 49.870)],
    [LatLng(40.380, 49.790), LatLng(40.392, 49.825), LatLng(40.402, 49.860), LatLng(40.408, 49.900), LatLng(40.412, 49.960)],
    [LatLng(40.366, 49.850), LatLng(40.371, 49.866), LatLng(40.380, 49.890), LatLng(40.392, 49.930), LatLng(40.400, 49.980)],
    [LatLng(40.430, 49.800), LatLng(40.418, 49.840), LatLng(40.410, 49.870), LatLng(40.395, 49.905), LatLng(40.375, 49.940)],
    [LatLng(40.440, 49.830), LatLng(40.425, 49.880), LatLng(40.428, 49.930), LatLng(40.440, 49.980)],
    [LatLng(40.360, 49.800), LatLng(40.395, 49.812), LatLng(40.430, 49.820), LatLng(40.470, 49.830)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final land = dark ? const Color(0xFF0B1326) : const Color(0xFFEFF2F7);
    final sea = dark ? const Color(0xFF050B18) : const Color(0xFFBFD3EA);
    final street = dark ? const Color(0xFF141E36) : const Color(0xFFFFFFFF);
    final avenue = dark ? const Color(0xFF223055) : const Color(0xFFFFFFFF);
    canvas.drawRect(Offset.zero & size, Paint()..color = land);
    // Street grid, in screen space but anchored to the map so it pans.
    final o = at(const LatLng(40.4, 49.85));
    final g = Paint()
      ..color = street
      ..strokeWidth = dark ? 2 : 3;
    const step = 46.0;
    for (var x = o.dx % step - step; x < size.width + step; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height * .18, size.height), g);
    }
    for (var y = o.dy % step - step; y < size.height + step; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - size.width * .1), g);
    }
    final a = Paint()
      ..color = avenue
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final av in _avenues) {
      final path = Path()..moveTo(at(av.first).dx, at(av.first).dy);
      for (final p in av.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(path, a);
    }
    final coast = Path()..moveTo(at(_coast.first).dx, at(_coast.first).dy);
    for (final p in _coast.skip(1)) {
      coast.lineTo(at(p).dx, at(p).dy);
    }
    coast
      ..lineTo(at(_coast.last).dx, size.height + 4000)
      ..lineTo(at(_coast.first).dx - 4000, size.height + 4000)
      ..close();
    canvas.drawPath(coast, Paint()..color = sea);
    for (final (pts, color, w) in lines) {
      if (pts.length < 2) continue;
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = w
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round);
    }
    for (final (c, r, fill, stroke) in circles) {
      canvas.drawCircle(c, r, Paint()..color = fill);
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_SketchPainter o) => true;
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
    final key = '${m.look}|${m.photo}|$dark|$dpr';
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
        final img = m.photo == null || m.photoPin == null ? null : await _photo(m.photo!);
        final png = await renderPinPng(img == null ? m.pin : m.photoPin!(img), m.size, dpr, theme);
        img?.dispose();
        _cache[key] = gm.BitmapDescriptor.bytes(png, imagePixelRatio: dpr);
        // No network just now: the plain pin stays a minute, then it is tried again.
        if (m.photo != null && img == null) Timer(const Duration(minutes: 1), () => _cache.remove(key));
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

/// Decoded pin photo, or null when it does not arrive in 5 s.
Future<ui.Image?> _photo(String url) async {
  final done = Completer<ui.Image?>();
  final stream = CachedNetworkImageProvider(url, maxWidth: 160).resolve(ImageConfiguration.empty);
  final listener = ImageStreamListener((i, _) {
    if (!done.isCompleted) done.complete(i.image.clone());
    i.dispose();
  }, onError: (_, __) {
    if (!done.isCompleted) done.complete(null);
  });
  stream.addListener(listener);
  final img = await done.future.timeout(const Duration(seconds: 5), onTimeout: () {
    done.complete(null);
    return null;
  });
  stream.removeListener(listener);
  return img;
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

/// A person or mechanic drawn with their photo. The map passes the decoded
/// [image]; the keyless preview and lists pass [url].
class PhotoPin extends StatelessWidget {
  final ui.Image? image;
  final String? url;
  final Color ring;
  final double size, radius;
  final bool dim;
  const PhotoPin({super.key, this.image, this.url, required this.ring, this.size = 42, double? radius, this.dim = false})
      : radius = radius ?? size / 2;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: dim ? .6 : 1,
        child: Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: ring, borderRadius: BorderRadius.circular(radius)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius - 3),
            child: image != null
                ? RawImage(image: image, fit: BoxFit.cover)
                : Image(image: CachedNetworkImageProvider(url!, maxWidth: 160), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
          ),
        ),
      );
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
        child: Icon(Icons.build_rounded, size: 16, color: selected ? context.ym.onAccent : context.ym.ink),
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
          child: const Icon(Icons.local_shipping_rounded, size: 17, color: Colors.white),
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
        child: Icon(Icons.two_wheeler_rounded, size: 19, color: context.ym.surface),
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
