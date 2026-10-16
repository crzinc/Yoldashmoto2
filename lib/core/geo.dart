import 'dart:typed_data';
import 'package:latlong2/latlong.dart';

/// Default city center (Baku) when GPS is unavailable.
const bakuCenter = LatLng(40.4093, 49.8671);

const _dist = Distance();

double kmBetween(LatLng a, LatLng b) =>
    _dist.as(LengthUnit.Meter, a, b) / 1000.0;

/// UI language for unit labels; kept in sync by the app shell.
String unitsLang = 'az';

String unitLabel(String unit) => const {
      'm': {'az': 'm', 'ru': 'м', 'en': 'm'},
      'km': {'az': 'km', 'ru': 'км', 'en': 'km'},
      'min': {'az': 'dəq', 'ru': 'мин', 'en': 'min'},
    }[unit]?[unitsLang] ?? unit;

String fmtKm(double km) => km < 1
    ? '${(km * 1000).round()} ${unitLabel('m')}'
    : '${km.toStringAsFixed(km < 10 ? 1 : 0)} ${unitLabel('km')}';

/// EWKT for inserts into geography(Point,4326) columns.
String ewkt(LatLng p) => 'SRID=4326;POINT(${p.longitude} ${p.latitude})';

/// Parses a PostGIS point as delivered by PostgREST / Realtime:
/// hex EWKB (`0101000020E6100000…`), GeoJSON map, or EWKT string.
LatLng? parsePoint(dynamic g) {
  try {
    if (g == null) return null;
    if (g is Map) {
      final c = g['coordinates'] as List;
      return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
    }
    if (g is String) {
      final m = RegExp(r'POINT\s*\(\s*([-\d.eE]+)\s+([-\d.eE]+)\s*\)')
          .firstMatch(g);
      if (m != null) {
        return LatLng(double.parse(m.group(2)!), double.parse(m.group(1)!));
      }
      if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(g) && g.length >= 42) {
        return _parseEwkbHex(g);
      }
    }
  } catch (_) {}
  return null;
}

LatLng? _parseEwkbHex(String hex) {
  final bytes = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  final bd = ByteData.sublistView(bytes);
  final endian = bytes[0] == 1 ? Endian.little : Endian.big;
  final type = bd.getUint32(1, endian);
  var off = 5;
  if (type & 0x20000000 != 0) off += 4; // SRID present
  if ((type & 0xFF) != 1) return null; // not a point
  final x = bd.getFloat64(off, endian);
  final y = bd.getFloat64(off + 8, endian);
  return LatLng(y, x);
}

/// Coordinates from a row: prefers explicit lat/lng columns, then geom.
LatLng? rowPoint(Map<String, dynamic> row,
    {String lat = 'lat', String lng = 'lng', String geom = 'geom'}) {
  final la = row[lat], ln = row[lng];
  if (la is num && ln is num) return LatLng(la.toDouble(), ln.toDouble());
  return parsePoint(row[geom]);
}
