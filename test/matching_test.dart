import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/models.dart';
import 'package:yoldashmoto/core/services.dart';
import 'package:yoldashmoto/core/store.dart';

void main() {
  sosSlotTests();
  group('Broadcast matching (§12)', () {
    final all = [
      {'id': 'm1', 'online': true, 'blocked': false, 'distKm': 1.0, 'services': ['engine']},
      {'id': 'm2', 'online': false, 'blocked': false, 'distKm': 0.5, 'services': ['engine']},
      {'id': 'm3', 'online': true, 'blocked': false, 'distKm': 30.0, 'services': ['engine']},
      {'id': 'm4', 'online': true, 'blocked': false, 'distKm': 2.0, 'services': ['tire']},
    ];
    test('eligible: online + radius + problem match', () {
      final e = MatchingService.eligible(all, radiusKm: 10, problem: 'engine');
      expect(e.map((m) => m['id']), ['m1']);
    });
    test('widen once finds farther mechanic', () {
      final e = MatchingService.eligible(all, radiusKm: 35, problem: 'engine');
      expect(e.map((m) => m['id']), containsAll(['m1', 'm3']));
    });
    test('timeout constants', () {
      expect(MatchingService.searchTimeoutSec, 60);
      expect(MatchingService.widenKm, 10);
    });
  });
}

void sosSlotTests() {
  group('SOS: one mechanic + one tow', () {
    final s = SosEvent(
        id: 's', problemId: 'tire', point: const LatLng(40.4, 49.86), createdAt: DateTime(2026),
        mechTaken: 'm1', towTaken: null);
    test('hidden from other mechanics, not from me or riders or tows', () {
      expect(s.takenFor('mechanic', 'm2'), isTrue);
      expect(s.takenFor('mechanic', 'm1'), isFalse);
      expect(s.takenFor(null, 'r1'), isFalse);
      expect(s.takenFor('tow', 't1'), isFalse);
    });
    test('helper kind: approved mechanic page, public tow page', () {
      const mp = MechProfile(id: 'p', status: 'approved', kind: 'mobile', displayName: 'M', services: []);
      const unpaid = MechProfile(id: 'p', status: 'unpaid', kind: 'mobile', displayName: 'M', services: []);
      const tow = TowInfo(id: 't', name: 'T', distKm: 0, rating: 5, priceLines: []);
      const hidden = TowInfo(id: 't', name: 'T', distKm: 0, rating: 5, priceLines: [], verified: false);
      expect(helperKindOf(mp, null), 'mechanic');
      expect(helperKindOf(unpaid, tow), 'tow');
      expect(helperKindOf(unpaid, hidden), isNull);
      expect(helperKindOf(null, null), isNull);
    });
  });
}
