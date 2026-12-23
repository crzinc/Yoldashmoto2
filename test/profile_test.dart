import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yoldashmoto/core/demo.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/models.dart';
import 'package:yoldashmoto/core/router.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/core/theme.dart';
import 'package:yoldashmoto/core/widgets.dart';
import 'package:yoldashmoto/features/garage_history_profile.dart';
import 'package:yoldashmoto/features/profile.dart';
import 'package:yoldashmoto/features/social_login.dart';

const _mech = MechProfile(id: 'm1', status: 'approved', kind: 'both', displayName: 'Kamran Usta', services: ['petrol']);

Future<GoRouter> _open(WidgetTester t, String lang, Session session, String route, {MechProfile? mech}) async {
  t.view.physicalSize = const Size(360 * 3, 2600 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final refresh = SessionRefresh(session);
  // The map's brand bar is wider than the test font allows; skip it unless
  // the redirect to /setup is what is being tested.
  final router = session.needsSetup
      ? buildRouter(refresh)
      : GoRouter(initialLocation: route, routes: [
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
          GoRoute(path: '/u/:id', builder: (_, st) => PublicProfileScreen(id: st.pathParameters['id']!)),
        ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang))),
      sessionProvider.overrideWith((_) => SessionN(session)),
      profileNameProvider.overrideWith((_) => 'Rza'),
      myMechProvider.overrideWith((_) async => mech),
    ],
    child: Consumer(builder: (_, ref, __) {
      ref.listen(sessionProvider, (_, s) => refresh.value = s);
      return MaterialApp.router(
        theme: YmTheme.light,
        routerConfig: router,
        locale: Locale(lang),
        supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      );
    }),
  ));
  await _settle(t);
  return router;
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 400));
  }
}

String _jwt(Object amr) => 'x.${base64Url.encode(utf8.encode(jsonEncode({'amr': amr}))).replaceAll('=', '')}.y';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('linked accounts signing in with Google are recognised', () {
    expect(isSocialSession(_jwt([{'method': 'oauth', 'timestamp': 1}])), true);
    expect(isSocialSession(_jwt([{'method': 'password', 'timestamp': 1}])), false);
    expect(isSocialSession(_jwt([{'method': 'oauth'}, {'method': 'password'}])), false);
    expect(isSocialSession('broken'), false);
    expect(isSocialSession(null), false);
    expect(linkErrorKey('AuthException: Identity is already linked to another user'), 'googleTaken');
    expect(linkErrorKey('Manual linking is disabled'), 'googleLinkFailed');
  });

  for (final lang in ['az', 'ru', 'en']) {
    final l = L10n(lang);
    testWidgets('[$lang] first Google sign-in asks nickname and bike, then opens the app', (t) async {
      final bikes = [...Demo.bikes];
      addTearDown(() => Demo.bikes
        ..clear()
        ..addAll(bikes));
      final router = await _open(t, lang, const Session(loggedIn: true, needsSetup: true), '/map');
      String at() => router.routerDelegate.currentConfiguration.uri.path;
      expect(at(), '/setup');
      router.go('/market');
      await _settle(t);
      expect(at(), '/setup', reason: 'cannot be skipped');

      final done = find.text(l.t('setupDone'));
      await t.tap(done);
      await _settle(t);
      expect(at(), '/setup');
      expect(find.text(l.t('errUsername')), findsOneWidget);
      await t.pump(const Duration(seconds: 5));

      await t.enterText(find.widgetWithText(TextField, l.t('usernameHint')), 'rza_moto');
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(find.text(l.t('nickFree')), findsOneWidget);
      await t.tap(done);
      await _settle(t);
      expect(find.text(l.t('errBikeForm')), findsOneWidget, reason: 'the bike is asked too');
      await t.pump(const Duration(seconds: 5));

      await t.tap(find.text(l.t('noBikeYet')));
      await _settle(t);
      await t.tap(done);
      await _settle(t);
      await t.tap(find.text(l.t('continueNoPhone')));
      await _settle(t);
      expect(at(), '/profile');
      expect(find.textContaining('@rza_moto'), findsWidgets);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('[$lang] rider profile: bikes, tabs, bike sheet with photo', (t) async {
      await _open(t, lang, const Session(loggedIn: true), '/profile');
      expect(find.byType(ProfileHead), findsOneWidget);
      expect(find.text('Honda CB125F'), findsOneWidget);
      expect(find.text(l.t('pfAddPhoto')), findsOneWidget);
      expect(find.text(l.t('partAdd')), findsNothing);
      await t.tap(find.text('Honda CB125F'));
      await _settle(t);
      expect(find.text(l.t('pfBikePhoto')), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('[$lang] a mechanic sees the listed parts on the profile', (t) async {
      await _open(t, lang, const Session(loggedIn: true, role: UserRole.mechanic), '/profile', mech: _mech);
      final grid = find.byType(SquareGrid);
      expect(find.descendant(of: grid, matching: find.byType(PhotoCaption)), findsNWidgets(4));
      expect(find.descendant(of: grid, matching: find.text('45 ₼')), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });

    testWidgets('[$lang] public profile and a hidden one', (t) async {
      final router = await _open(t, lang, const Session(loggedIn: true), '/u/d1');
      expect(find.text('Elvin Məmmədov'), findsWidgets);
      expect(find.text('Yamaha MT-07'), findsOneWidget);
      expect(find.text('✓ ${l.t('pfFriend')}'), findsOneWidget);
      unawaitedPush(router, '/u/nobody');
      await _settle(t);
      expect(find.text(l.t('pfGone')), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
    });
  }
}

void unawaitedPush(GoRouter r, String loc) {
  r.push(loc);
}
