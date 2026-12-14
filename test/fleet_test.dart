import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yoldashmoto/core/fleet.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/l10n_features.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/features/fleet.dart';

FleetDay _d(String id, DateTime day, double km, {int sec = 3600, double max = 50}) =>
    FleetDay(courierId: id, name: id.toUpperCase(), day: day, km: km, rideSec: sec, maxKmh: max);

void main() {
  group('fleet maths', () {
    test('a GPS step counts only real movement', () {
      const a = LatLng(40.4093, 49.8671);
      const b = LatLng(40.4183, 49.8671); // ~1 km north
      expect(fleetStep(a, b, const Duration(minutes: 2)), closeTo(1.0, .02));
      expect(fleetStep(a, const LatLng(40.40935, 49.8671), const Duration(seconds: 5)), 0, reason: 'jitter');
      expect(fleetStep(a, b, const Duration(seconds: 10)), 0, reason: '360 km/h jump');
    });

    test('totals per courier, best first', () {
      final t = DateTime(2026, 12, 15);
      final rows = fleetTotals([
        _d('a', t, 40, sec: 7200, max: 55),
        _d('a', t.subtract(const Duration(days: 1)), 60, max: 61),
        _d('b', t, 120, sec: 14400),
      ]);
      expect(rows.map((r) => r.courierId), ['b', 'a']);
      expect(rows[1].km, 100);
      expect(rows[1].rideSec, 10800);
      expect(rows[1].maxKmh, 61);
      expect(rows[1].activeDays, 2);
      expect(rows[0].avgKmh, 30);
    });

    test('per-day series is zero-filled', () {
      final t = DateTime(2026, 12, 15);
      final s = fleetPerDay([_d('a', t, 10), _d('b', t, 5)], DateTime(2026, 12, 13), t);
      expect(s.map((e) => e.$2), [0, 0, 15]);
    });

    test('streak counts back from today or yesterday', () {
      final t = DateTime(2026, 12, 15);
      DateTime ago(int n) => DateTime(2026, 12, 15 - n);
      expect(fleetStreak([_d('a', ago(0), 5), _d('a', ago(1), 5), _d('a', ago(3), 5)], t), 2);
      expect(fleetStreak([_d('a', ago(1), 5), _d('a', ago(2), 5)], t), 2, reason: 'today not ridden yet');
      expect(fleetStreak([_d('a', ago(0), .4)], t), 0, reason: 'under 1 km');
    });
  });

  test('every fleet string has az/ru/en with the same placeholders', () {
    final keys = featureStrings.keys.where((k) => k.startsWith('fl'));
    expect(keys.length, greaterThan(100));
    final ph = RegExp(r'\{\w+\}');
    for (final k in keys) {
      final m = featureStrings[k]!;
      final az = ph.allMatches(m['az']!).map((e) => e[0]).toSet();
      for (final lang in ['az', 'ru', 'en']) {
        expect(m[lang]?.trim(), isNotEmpty, reason: '$k.$lang');
        expect(ph.allMatches(m[lang]!).map((e) => e[0]).toSet(), az, reason: '$k.$lang placeholders');
      }
    }
  });

  group('screens (demo data)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    for (final lang in ['az', 'ru', 'en']) {
      testWidgets('start, owner tabs and courier view build ($lang)', (tester) async {
        tester.view.physicalSize = const Size(375 * 3, 812 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final l = L10n(lang);
        Future<void> show() async {
          await tester.pumpWidget(ProviderScope(
            key: UniqueKey(),
            overrides: [settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang)))],
            child: MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const FleetScreen(),
            ),
          ));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
        }

        FleetRepo.demoSwitch(FleetRole.none);
        await show();
        await tester.scrollUntilVisible(find.text(l.t('flIRide')), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text(l.t('flIOwn')), findsOneWidget);

        FleetRepo.demoSwitch(FleetRole.owner);
        await show();
        expect(find.text(l.t('flGoHelp')), findsWidgets, reason: 'the demo crash shows a help button');
        expect(find.text('Nigar Əliyeva'), findsWidgets);
        for (final tab in ['flTabReport', 'flTabBoard', 'flTabTeam']) {
          await tester.ensureVisible(find.text(l.t(tab)));
          await tester.pump();
          await tester.tap(find.text(l.t(tab)));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: tab);
        }
        expect(find.text('YM7K2Q9D'), findsOneWidget);

        FleetRepo.demoSwitch(FleetRole.courier);
        await show();
        expect(find.text(l.t('flStartShift')), findsOneWidget);
        await tester.scrollUntilVisible(find.text(l.t('flYou')), 300, scrollable: find.byType(Scrollable).first);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
