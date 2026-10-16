import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/backend.dart';

void main() {
  group('Offline outbox', () {
    test('encodeSosOp round-trips through pipe format', () {
      final op = Backend.encodeSosOp(
        problemId: 'tire',
        point: const LatLng(40.4093, 49.8671),
        comment: 'flat near Sahil',
      );
      final parts = op.split('|');
      expect(parts[0], 'sos');
      expect(parts[1], 'tire');
      expect(double.parse(parts[2]), closeTo(40.4093, 1e-6));
      expect(double.parse(parts[3]), closeTo(49.8671, 1e-6));
      expect(parts[4], 'flat near Sahil');
    });

    test('queue enqueue/remove keeps order', () {
      final q = OfflineQueueN();
      q.enqueue('sos|tire|40.4|49.8|a');
      q.enqueue('sos|fuel|40.5|49.9|b');
      expect(q.state, hasLength(2));
      q.remove('sos|tire|40.4|49.8|a');
      expect(q.state, ['sos|fuel|40.5|49.9|b']);
      q.clear();
      expect(q.state, isEmpty);
    });
  });
}
