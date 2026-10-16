import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yoldashmoto/app.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/core/widgets.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('welcome → role → form renders in $lang', (tester) async {
      final l = L10n(lang);
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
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
      expect(find.text(l.t('garageName').toUpperCase()), findsOneWidget);
      expect(find.text(l.t('username').toUpperCase()), findsOneWidget);
      expect(find.text(l.t('garagePlace').toUpperCase()), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('admin entrance opens the admin sign-in screen', (tester) async {
    const l = L10n('ru');
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: 'ru')))],
      child: const YoldashApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.t('adminLogin')));
    await tester.pumpAndSettle();
    expect(find.text(l.t('adminLoginSub')), findsOneWidget);
    expect(find.text(l.t('forgotPassword')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
