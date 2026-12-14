import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yoldashmoto/app.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/core/widgets.dart';
import 'package:yoldashmoto/features/auth.dart' show welcomeSlides;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  _slideshowTest();

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('welcome → role → form renders in $lang', (tester) async {
      final l = L10n(lang);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      _stillWelcome(tester);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang)))],
        child: const YoldashApp(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.t('register')));
      await tester.pumpAndSettle();
      expect(find.byType(YmRoleCard), findsNWidgets(3));
      await tester.tap(find.byType(YmRoleCard).at(1)); // mechanic
      await tester.pump();
      await tester.tap(find.text(l.t('continue')));
      await tester.pumpAndSettle();
      expect(find.text(l.up(l.t('garageName'))), findsOneWidget);
      expect(find.text(l.up(l.t('username'))), findsOneWidget);
      expect(find.text(l.up(l.t('garagePlace'))), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('welcome has no separate admin entrance', (tester) async {
    const l = L10n('ru');
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    _stillWelcome(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: 'ru')))],
      child: const YoldashApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text(l.t('login')), findsOneWidget);
    expect(find.text(l.t('adminLogin')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _slideshowTest() {
  testWidgets('welcome photos change every 5 s', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YoldashApp()));
    await tester.pump(const Duration(seconds: 1));
    bool shows(String f) => find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.endsWith(f)).evaluate().isNotEmpty;
    expect(shows(welcomeSlides[0].$1), isTrue);
    expect(shows(welcomeSlides[1].$1), isFalse);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 2));
    expect(shows(welcomeSlides[1].$1), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox()); // dispose: stops the timer
  });
}

/// The welcome slideshow never settles; "reduce motion" keeps it still.
void _stillWelcome(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}
