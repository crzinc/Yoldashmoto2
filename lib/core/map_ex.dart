import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'config.dart';
import 'geo.dart';

/// In-app route line + ETA. Optional OSRM-compatible ROUTING_URL;
/// otherwise a straight line with an estimated ETA.

List<LatLng> decodePolyline(String s) {
  final out = <LatLng>[];
  var i = 0, lat = 0, lng = 0;
  while (i < s.length) {
    var b = 0, shift = 0, res = 0;
    do {
      b = s.codeUnitAt(i++) - 63;
      res |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    final dlat = (res & 1) != 0 ? ~(res >> 1) : (res >> 1);
    lat += dlat;
    shift = 0;
    res = 0;
    do {
      b = s.codeUnitAt(i++) - 63;
      res |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    final dlng = (res & 1) != 0 ? ~(res >> 1) : (res >> 1);
    lng += dlng;
    out.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return out;
}

class RouteInfo {
  final List<LatLng> points;
  final double km, minutes;
  const RouteInfo(this.points, this.km, this.minutes);
}

/// Straight line with an urban ETA estimate (×1.3 for roads, 25 km/h).
RouteInfo straightRoute(LatLng a, LatLng b) {
  final km = kmBetween(a, b) * 1.3;
  return RouteInfo([a, b], km, km / 25 * 60);
}

/// Road route when ROUTING_URL is configured, otherwise [straightRoute].
/// Turn-by-turn navigation is always handed off to Waze / Google Maps.
Future<RouteInfo?> fetchRoute(LatLng a, LatLng b) async {
  if (AppConfig.routingUrl.isEmpty) return straightRoute(a, b);
  try {
    final base = AppConfig.routingUrl;
    final u = Uri.parse(
        '$base/route/v1/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}?overview=full&geometries=polyline');
    final r = await http.get(u).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return straightRoute(a, b);
    final j = jsonDecode(r.body);
    final routes = (j['routes'] as List);
    if (routes.isEmpty) return straightRoute(a, b);
    final g = routes.first['geometry'] as String;
    final km = (routes.first['distance'] as num) / 1000;
    final min = (routes.first['duration'] as num) / 60;
    return RouteInfo(decodePolyline(g), km.toDouble(), min.toDouble());
  } catch (_) {
    return straightRoute(a, b);
  }
}

String etaText(double min) {
  final u = unitLabel('min');
  return min < 1 ? '<1 $u' : '${min.toStringAsFixed(0)} $u';
}
