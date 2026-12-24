import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/features/electro_garage.dart';

void main() {
  test('models and prices match electrogarage.az', () {
    expect({for (final m in egModels) m.id: m.price}, {'tc': 3900, 'tsx': 3900, 'tcmax': 7500, 'tssh': 6500, 'tcw': 6500, 'mnk3': 2000, 'mnw8': 2000});
    expect(egModels.where((m) => m.popular).map((m) => m.id), ['tc', 'tsx']);
    expect(egModelById('tcmax')!.speed, 110);
    expect(egModelById('tc')!.range2, 280);
    expect(egModelById('tcmax')!.range2, isNull);
    expect(egModelById('mnk3')!.fullName, 'Luyuan MNK3');
    expect(egModelById('mnw8')!.oldPrice, 2600);
  });

  test('every image of every model and both logos exist', () {
    final files = {
      egLogoDark,
      egLogoLight,
      for (final m in egModels) ...[
        egImg(m.banner),
        for (final c in m.colors) egImg(c.img),
        for (final g in m.gallery) egImg(g),
        for (final d in m.details) egImg(d.img),
      ],
    };
    for (final f in files) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
  });

  test('each model has a colour, 0 or 4 details and specs', () {
    for (final m in egModels) {
      expect(m.colors, isNotEmpty, reason: m.id);
      expect(m.details.length, anyOf(0, 4), reason: m.id);
      expect(m.specs.any((s) => s.$2.contains('km/saat')), isTrue, reason: m.id);
    }
  });

  test('savings calculator matches the site formula', () {
    // 30 km a day, petrol 1.10 ₼/L: 10950 km × 3.5 L/100 km × 1.10 ≈ 422 ₼; 10950 × 4.5 kWh/100 km × 0.10 ≈ 49 ₼.
    expect(egYearlyCost(dailyKm: 30, fuelPrice: 1.10), (422, 49));
  });

  test('WhatsApp order names the model, colour and price', () {
    final u = egWhatsAppUri(const L10n('az'), egModelById('tcmax'), 'Qara');
    expect(u.host, 'wa.me');
    expect(u.path, '/${EgContacts.whatsapp}');
    expect(u.queryParameters['text'], contains('Super Soco TC Max (Qara)'));
    expect(u.queryParameters['text'], contains('7 500'));
  });

  test('all Electro Garage texts exist in az, ru and en', () {
    final keys = RegExp(r"l\.[tf]\('(eg\w+)'")
        .allMatches(File('lib/features/electro_garage.dart').readAsStringSync())
        .map((m) => m.group(1)!)
        .toSet();
    expect(keys, isNotEmpty);
    for (final lang in ['az', 'ru', 'en']) {
      final l = L10n(lang);
      for (final k in keys) {
        expect(l.t(k), isNot(k), reason: '$lang/$k');
      }
    }
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('shop and every model page build ($lang)', (tester) async {
      tester.view.physicalSize = const Size(375 * 3, 812 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<void> pump(Widget w) => tester.pumpWidget(ProviderScope(
            overrides: [settingsProvider.overrideWith((_) => SettingsN(Settings(lang: lang)))],
            child: MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: w,
            ),
          ));
      await pump(Scaffold(body: EgShopView(segment: EgSegment(tab: 'shop', l: L10n(lang), onChanged: (_) {}))));
      await tester.pump();
      expect(find.text(L10n(lang).t('egHeroL1')), findsOneWidget);
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.widgetWithText(EgModelCard, 'TSx'), 400, scrollable: list);
      await tester.scrollUntilVisible(find.text(L10n(lang).t('egFaqTitle')), 400, scrollable: list);
      expect(tester.takeException(), isNull);
      for (final m in egModels) {
        await pump(EgModelScreen(key: ValueKey(m.id), id: m.id));
        await tester.pump();
        expect(find.text(m.slogan), findsWidgets);
        expect(tester.takeException(), isNull, reason: m.id);
      }
    });
  }
}
