import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yoldashmoto/core/theme.dart';
import 'package:yoldashmoto/features/auth.dart';
import 'package:yoldashmoto/features/social_login.dart';

void main() {
  test('buttons per platform', () {
    const both = {'google': true, 'apple': true};
    const g = {'google': true, 'apple': false};
    expect(socialButtons(both, TargetPlatform.android), (google: true, apple: false));
    expect(socialButtons(both, TargetPlatform.iOS), (google: true, apple: true));
    // App Store rule 4.8: never Google alone on an iPhone.
    expect(socialButtons(g, TargetPlatform.iOS), (google: false, apple: false));
    expect(socialButtons(null, TargetPlatform.android), (google: false, apple: false));
  });

  test('social accounts are told apart by e-mail', () {
    expect(isSocialEmail('a@gmail.com'), true);
    expect(isSocialEmail('rza@users.yoldashmoto.app'), false);
    expect(isSocialEmail('994501234567@phone.yoldashmoto.app'), false);
    expect(isSocialEmail(null), false);
  });

  for (final on in [true, false]) {
    testWidgets('login screen, providers ${on ? 'on' : 'off'}', (t) async {
      t.view.physicalSize = const Size(375 * 3, 667 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [socialProvidersProvider.overrideWith((_) async => (google: on, apple: on))],
        child: MaterialApp(theme: YmTheme.light, home: const LoginScreen()),
      ));
      await t.pumpAndSettle();
      expect(find.text('Google ilə davam et'), on ? findsOneWidget : findsNothing);
      expect(find.text('Apple ilə davam et'), on ? findsOneWidget : findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
