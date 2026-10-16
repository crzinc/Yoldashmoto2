import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/backend.dart';
import 'package:yoldashmoto/core/geo.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/models.dart';

void main() {
  group('PostGIS point parsing', () {
    test('hex EWKB (PostgREST / Realtime default)', () {
      // SELECT 'SRID=4326;POINT(49.8671 40.4093)'::geography
      const hex = '0101000020E6100000492EFF21FDEE48405C2041F163344440';
      final p = parsePoint(hex)!;
      expect(p.latitude, closeTo(40.4093, 1e-6));
      expect(p.longitude, closeTo(49.8671, 1e-6));
    });
    test('EWKT and GeoJSON', () {
      expect(parsePoint('SRID=4326;POINT(49.8 40.4)'), const LatLng(40.4, 49.8));
      expect(parsePoint({'type': 'Point', 'coordinates': [49.8, 40.4]}), const LatLng(40.4, 49.8));
    });
    test('garbage is null, not a crash', () {
      expect(parsePoint('nope'), isNull);
      expect(parsePoint(42), isNull);
      expect(parsePoint(null), isNull);
    });
    test('rowPoint prefers explicit lat/lng', () {
      expect(rowPoint({'lat': 1.5, 'lng': 2.5, 'geom': 'POINT(9 9)'}), const LatLng(1.5, 2.5));
    });
  });

  group('Phones', () {
    test('normalizes local formats to E.164', () {
      expect(normalizePhone('+994 50 123 45 67'), '+994501234567');
      expect(normalizePhone('050 123 45 67'), '+994501234567');
      expect(normalizePhone('501234567'), '+994501234567');
      expect(normalizePhone('00994501234567'), '+994501234567');
    });
    test('validation', () {
      expect(isValidPhone('+994 50 123 45 67'), isTrue);
      expect(isValidPhone('+994 '), isFalse);
      expect(isValidPhone('123'), isFalse);
    });
    test('synthetic email is stable across formats', () {
      expect(phoneToEmail(normalizePhone('050 123 45 67')), phoneToEmail(normalizePhone('+994501234567')));
    });
  });

  group('L10n', () {
    test('russian plurals', () {
      const l = L10n('ru');
      expect(l.n('listingsCount', 1), '1 объявление');
      expect(l.n('listingsCount', 3), '3 объявления');
      expect(l.n('listingsCount', 5), '5 объявлений');
      expect(l.n('listingsCount', 11), '11 объявлений');
      expect(l.n('listingsCount', 22), '22 объявления');
    });
    test('english plurals and fallbacks', () {
      const l = L10n('en');
      expect(l.n('ordersDone', 1), '1 job');
      expect(l.n('ordersDone', 2), '2 jobs');
      expect(l.t('no_such_key'), 'no_such_key');
      expect(l.problemName('Oil change'), 'Oil change');
    });
    test('every key has all three languages', () {
      for (final lang in L10n.langs) {
        final l = L10n(lang);
        for (final s in OrderStatus.values) {
          expect(l.t('st_${s.name}'), isNot('st_${s.name}'));
        }
        for (final p in [...L10n.problemIds, ...L10n.serviceIds]) {
          expect(l.problemName(p), isNot(p));
        }
      }
    });
  });

  group('Order status', () {
    test('parse + live flags', () {
      expect(OrderStatusX.parse('onTheWay'), OrderStatus.onTheWay);
      expect(OrderStatusX.parse('garbage'), OrderStatus.searching);
      expect(OrderStatus.completed.isLive, isTrue);
      expect(OrderStatus.closed.isLive, isFalse);
      expect(OrderStatus.searching.hasMechanic, isFalse);
    });
  });

  test('distance formatting', () {
    expect(fmtKm(0.42), '420 m');
    expect(fmtKm(3.25), '3.3 km');
    expect(fmtKm(14.6), '15 km');
  });
}
