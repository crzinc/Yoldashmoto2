import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/core/theme.dart';
import 'package:yoldashmoto/features/directory_tow.dart';
import 'package:yoldashmoto/features/forum.dart';
import 'package:yoldashmoto/features/mechanic.dart';
import 'package:yoldashmoto/features/sos.dart';

/// Narrow phone (360 dp) in every language: no overflow, the main texts show.

Future<void> _pump(WidgetTester tester, String lang, Widget home, {String path = '/'}) async {
  tester.view.physicalSize = const Size(360 * 3, 1600 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: path, routes: [
    GoRoute(path: '/', builder: (_, __) => home),
    GoRoute(path: '/forum/:id', builder: (_, st) => ForumPostScreen(id: st.pathParameters['id']!)),
    GoRoute(path: '/call/new', builder: (_, __) => const CallMechanicScreen()),
    GoRoute(path: '/call/track', builder: (_, __) => const OrderTrackScreen()),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang)))],
    // Same locale setup as the app (upper case follows the language).
    child: MaterialApp.router(
      theme: YmTheme.light,
      routerConfig: router,
      locale: Locale(lang),
      supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('SOS quick tags', () {
    const l = L10n('en');
    String label(String t) => l.t('sosTag_$t');

    test('tags go first, in a fixed order, then the note', () {
      expect(composeSosNote({'fuel', 'flat'}, '  Khirdalan turn ', label), '🛞 Flat tire, ⛽ Out of fuel · Khirdalan turn');
    });
    test('tags only / note only / nothing', () {
      expect(composeSosNote({'crash'}, '', label), '💥 Crash');
      expect(composeSosNote({}, 'near the bridge', label), 'near the bridge');
      expect(composeSosNote({}, '   ', label), '');
    });
    test('every tag is translated in all languages', () {
      for (final lang in ['az', 'ru', 'en']) {
        for (final t in sosTags) {
          expect(L10n(lang).t('sosTag_$t'), isNot('sosTag_$t'), reason: '$lang/$t');
        }
      }
    });
  });

  for (final lang in L10n.langs) {
    final l = L10n(lang);

    testWidgets('forum feed + thread ($lang)', (tester) async {
      await _pump(tester, lang, const ForumScreen());
      expect(find.text(l.up(l.t('forumTitle'))), findsOneWidget);
      expect(find.byType(ForumPostCard), findsWidgets);
      // Open the solved demo thread: best answer on top, usta badge.
      await tester.tap(find.text('Moped soyuq havada işə düşmür'));
      await tester.pumpAndSettle();
      expect(find.text(l.up(l.t('bestAnswer'))), findsOneWidget);
      expect(find.text(l.t('ustaBadge')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('forum: answer and vote in preview ($lang)', (tester) async {
      await _pump(tester, lang, const ForumPostScreen(id: 'p4'));
      final answer = 'Hər 500 km-dən bir ($lang).';
      await tester.enterText(find.byType(TextField).last, answer);
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text(answer), findsOneWidget);
      expect(find.text(l.t('replySent')), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_drop_up_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('new post form ($lang)', (tester) async {
      await _pump(tester, lang, const Scaffold(body: ForumPostForm()));
      expect(find.text(l.t('newPost')), findsOneWidget);
      for (final c in forumCats) {
        expect(find.text(l.t('fcat_$c')), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('workshops tab with the call card ($lang)', (tester) async {
      await _pump(tester, lang, const MastersScreen());
      expect(find.text(l.t('callStripTitle')), findsOneWidget);
      expect(find.text(l.t('callStripBtn')), findsWidgets);
      expect(find.byType(MasterCard), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('call a mechanic: engine first ($lang)', (tester) async {
      await _pump(tester, lang, const CallMechanicScreen());
      expect(find.text(l.up(l.t('engT_petrol'))), findsOneWidget);
      expect(find.text(l.up(l.t('engT_electric'))), findsOneWidget);
      await tester.tap(find.text(l.up(l.t('engT_electric'))));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(l.t('callNowBtn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SOS form asks petrol / electric, tags optional ($lang)', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      FlutterError.onError = errors.add;
      await _pump(tester, lang, const Scaffold(body: SingleChildScrollView(child: SosFormSheet())));
      FlutterError.onError = old;
      for (final e in errors) {
        debugPrint('ERR ${e.exceptionAsString()} :: ${e.informationCollector?.call().take(2).join(' ')}');
      }
      expect(errors, isEmpty);
      expect(find.text(l.up(l.t('engT_petrol'))), findsOneWidget);
      expect(find.text(l.up(l.t('engT_electric'))), findsOneWidget);
      // What happened is an optional tag, not a required problem.
      expect(find.text(l.t('sosTag_chain').replaceFirst(RegExp(r'^\S+\s+'), '')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
