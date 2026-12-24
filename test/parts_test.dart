import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yoldashmoto/core/demo.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/models.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/core/theme.dart';
import 'package:yoldashmoto/features/directory_tow.dart';
import 'package:yoldashmoto/features/marketplace.dart';
import 'package:yoldashmoto/features/parts.dart';

const _mech = MechProfile(id: 'm1', status: 'approved', kind: 'both', displayName: 'Kamran Usta', services: ['petrol']);

/// Narrow phone (360 dp): an overflow fails the test.
Future<void> _pump(WidgetTester tester, String lang, Widget home, {MechProfile? mech}) async {
  tester.view.physicalSize = const Size(360 * 3, 2400 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang))),
      myMechProvider.overrideWith((_) async => mech),
    ],
    child: MaterialApp(
      theme: YmTheme.light,
      locale: Locale(lang),
      supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  final saved = [...Demo.parts];
  setUp(() => Demo.parts
    ..clear()
    ..addAll(saved));

  for (final lang in ['az', 'ru', 'en']) {
    final l = L10n(lang);
    testWidgets('[$lang] parts tab: search, category, sheet', (tester) async {
      await _pump(tester, lang, const MarketScreen());
      await tester.tap(find.text(l.t('partsTab')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PartCard), findsNWidgets(6));
      await tester.tap(find.text(l.t('pc_carb')));
      await tester.pump();
      expect(find.byType(PartCard), findsOneWidget);
      await tester.tap(find.text(l.t('pc_carb')));
      await tester.enterText(find.byType(TextField).first, 'honda pz27');
      await tester.pump();
      expect(find.byType(PartCard), findsOneWidget);
      await tester.tap(find.byType(PartCard));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(l.t('partMechPage')), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text(l.t('edit')), findsNothing);
    });

    testWidgets('[$lang] the mechanic adds, sells and deletes a part', (tester) async {
      await _pump(tester, lang, const MyPartsScreen(), mech: _mech);
      expect(find.byType(PartCard), findsNWidgets(4));
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final form = find.byType(PartForm);
      Finder field(String hint) => find.descendant(of: form, matching: find.widgetWithText(TextField, hint));
      final publish = find.text(l.t('partPublish'));
      await tester.ensureVisible(publish);
      await tester.tap(publish);
      await tester.pump();
      expect(Demo.parts.length, 6, reason: 'category, name and price are required');
      await tester.tap(find.descendant(of: form, matching: find.text(l.t('pc_exhaust'))));
      await tester.enterText(field(l.t('partNameHint')), 'Yoshimura');
      await tester.enterText(field('45'), '120');
      await tester.pump();
      await tester.tap(publish);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final p = Demo.parts.first;
      expect((p.title, p.priceAzn, p.category, p.mechanicId, p.condition), ('Yoshimura', 120, 'exhaust', 'm1', 'new'));
      expect(find.byType(PartCard), findsNWidgets(5));

      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.text('Yoshimura'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(l.t('delete')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(l.t('delete')).last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(Demo.parts.length, 6);
    });

    testWidgets('[$lang] a rider is told parts come from mechanics', (tester) async {
      await _pump(tester, lang, PartsView(segment: const SizedBox()));
      await tester.tap(find.text(l.t('partAddShort')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(l.t('partMechOnlyBody')), findsOneWidget);
      expect(find.byType(PartForm), findsNothing);
    });

    testWidgets('[$lang] parts show on the mechanic page', (tester) async {
      await _pump(tester, lang, Scaffold(body: MasterSheet(m: Demo.mechanics.first)));
      expect(find.byType(PartCard), findsNWidgets(4));
    });

    test('[$lang] every category has a name', () {
      for (final c in partCats) {
        expect(l.t('pc_$c'), isNot('pc_$c'));
      }
    });
  }
}
