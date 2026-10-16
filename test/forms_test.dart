import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/backend.dart';
import 'package:yoldashmoto/core/map_ex.dart';
import 'package:yoldashmoto/core/pickers.dart';
import 'package:yoldashmoto/core/services.dart';

void main() {
  group('Usernames', () {
    test('normalized and validated', () {
      expect(normalizeUsername('  @Rashad_Moto '), 'rashad_moto');
      expect(isValidUsername('rashad.moto_1'), isTrue);
      expect(isValidUsername('ab'), isFalse);
      expect(isValidUsername('with space'), isFalse);
      expect(isValidUsername('кириллица'), isFalse);
      expect(isValidUsername('a' * 25), isFalse);
    });
    test('synthetic e-mail is case-insensitive and differs from legacy phone mail', () {
      expect(usernameToEmail('Rashad'), usernameToEmail('rashad'));
      expect(usernameToEmail('rashad'), isNot(phoneToEmail('+994501234567')));
    });
  });

  test('localPhone strips the +994 prefix for the phone input', () {
    expect(localPhone('+994501234567'), '50 123 45 67');
    expect(localPhone(''), '');
    expect(localPhone('+79991234567'), '+79991234567');
  });

  test('straight-line route has an urban ETA', () {
    final r = straightRoute(const LatLng(40.40, 49.85), const LatLng(40.40, 49.90));
    expect(r.points, hasLength(2));
    expect(r.km, greaterThan(4)); // ~4.2 km × 1.3
    expect(r.minutes, closeTo(r.km / 25 * 60, 1e-9));
  });

  testWidgets('location field with a value renders inside intrinsic layouts', (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: IntrinsicHeight(
              child: Column(children: [
                YmLocationField(label: 'Where', value: const LatLng(40.4, 49.86), onChanged: (_) {}),
              ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Where'.toUpperCase()), findsOneWidget);
    // Let the map's tile timers finish before the test ends.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
