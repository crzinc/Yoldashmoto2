import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/backend.dart';

void main() {
  group('Offline outbox', () {
    test('encode/decode round-trips id, time, problems, point, auto', () {
      final at = DateTime.utc(2026, 10, 16, 12);
      final op = Backend.encodeSosOp(
        id: 'a1b2',
        problemIds: const ['tire', 'chain'],
        point: const LatLng(40.4093, 49.8671),
        comment: 'flat | near Sahil',
        auto: true,
        at: at,
      );
      final d = Backend.decodeSosOp(op)!;
      expect(d.id, 'a1b2');
      expect(d.at, at);
      expect(d.problemIds, ['tire', 'chain']);
      expect(d.point.latitude, closeTo(40.4093, 1e-9));
      expect(d.point.longitude, closeTo(49.8671, 1e-9));
      expect(d.comment, 'flat | near Sahil');
      expect(d.auto, isTrue);
    });

    test('entries queued before "can move" was stored: crash = cannot move', () {
      final d = Backend.decodeSosOp(
          '{"v":2,"id":"o","at":"2026-10-16T12:00:00Z","p":["accident"],"lat":1,"lng":2,"c":"","auto":true}')!;
      expect(d.canMove, isFalse);
    });

    test('landmark and "can move" survive the outbox', () {
      final op = Backend.encodeSosOp(
          id: 'x', problemIds: const ['tire'], point: const LatLng(1, 2), landmark: 'Neftçilər 12', canMove: false);
      final d = Backend.decodeSosOp(op)!;
      expect(d.landmark, 'Neftçilər 12');
      expect(d.canMove, isFalse);
      expect(d.auto, isFalse);
    });

    test('legacy pipe entries still decode (fresh id, unknown time)', () {
      final d = Backend.decodeSosOp('sos|tire|40.4|49.8|a|b')!;
      expect(d.problemIds, ['tire']);
      expect(d.comment, 'a|b');
      expect(d.at, isNull);
      expect(d.id, hasLength(36));
    });

    test('garbage is dropped, not crashed on', () {
      expect(Backend.decodeSosOp('nonsense'), isNull);
      expect(Backend.decodeSosOp('{"v":2}'), isNull);
    });

    test('dropQueuedSos removes only the matching SOS', () {
      final q = OfflineQueueN();
      final a = Backend.encodeSosOp(id: 'a', problemIds: const ['tire'], point: const LatLng(1, 2));
      final b = Backend.encodeSosOp(id: 'b', problemIds: const ['fuel'], point: const LatLng(1, 2));
      q.enqueue(a);
      q.enqueue(b);
      expect(Backend.dropQueuedSos(q, 'a'), isTrue);
      expect(Backend.dropQueuedSos(q, 'zzz'), isFalse);
      expect(q.state, [b]);
    });

    test('queue enqueue/remove keeps order', () {
      final q = OfflineQueueN();
      q.enqueue('x');
      q.enqueue('y');
      q.remove('x');
      expect(q.state, ['y']);
      q.clear();
      expect(q.state, isEmpty);
    });
  });

  group('errorCode', () {
    test('server rate limit maps to a user message', () {
      expect(errorCode(Exception('rate_limit: too many SOS')), 'errRateLimit');
    });
  });
}
