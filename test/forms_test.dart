import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/core/backend.dart';
import 'package:yoldashmoto/core/l10n.dart';
import 'dart:ui' as ui;
import 'package:yoldashmoto/core/map_ex.dart';
import 'package:yoldashmoto/core/map_view.dart';
import 'package:yoldashmoto/core/theme.dart';
import 'package:yoldashmoto/core/models.dart';
import 'package:yoldashmoto/core/pickers.dart';
import 'package:yoldashmoto/core/play_billing.dart';
import 'package:yoldashmoto/core/repo.dart';
import 'package:yoldashmoto/core/demo.dart';
import 'package:yoldashmoto/core/services.dart';
import 'package:yoldashmoto/core/store.dart';
import 'package:yoldashmoto/features/billing.dart';
import 'package:yoldashmoto/features/marketplace.dart';
import 'package:yoldashmoto/features/sos.dart';

void main() {
  group('Usernames', () {
    test('normalized and validated', () {
      expect(normalizeUsername('  @Rashad_Moto '), 'rashad_moto');
      expect(isValidUsername('rashad.moto_1'), isTrue);
      expect(isValidUsername('ab'), isFalse);
      expect(isValidUsername('with space'), isFalse);
      expect(isValidUsername('кириллица'), isFalse);
      expect(isValidUsername('a' * 25), isFalse);
      expect(isValidUsername('123456789'), isFalse, reason: 'would log in as a phone number');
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

  group('Listing spec line', () {
    const ru = L10n('ru');
    test('electric: power · battery · range', () {
      const e = Listing(
          id: 'e', title: 'Yadea', city: 'Baku', priceAzn: 1, year: 2024, mileage: 0, type: 'scooter',
          engine: 'electric', powerKw: 3, batteryV: 72, batteryAh: 32, rangeKm: 70);
      expect(listingSpecLine(ru, e), '⚡ 3 кВт · 72 В 32 А·ч · 70 км');
    });
    test('petrol: cc · fuel system · strokes', () {
      const e = Listing(
          id: 'p', title: 'Honda', city: 'Baku', priceAzn: 1, year: 2022, mileage: 0, type: 'moto',
          cc: 150, fuelSystem: 'injector', strokes: 4);
      expect(listingSpecLine(ru, e), '150 см³ · Инжектор · 4Т');
      expect(listingSpecLine(const L10n('en'), e), '150 cc · Injector · 4T');
    });
    test('electric without specs still says electric', () {
      const e = Listing(
          id: 'x', title: 'Old', city: 'Baku', priceAzn: 1, year: 2020, mileage: 0, type: 'scooter', engine: 'electric');
      expect(listingSpecLine(ru, e), ru.t('eng_electric'));
    });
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
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('listing form switches fields with the engine type', (tester) async {
    const l = L10n('az');
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // Same locale setup as the app, so labels are upper-cased for az ("İ").
    await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
            locale: Locale('az'),
            supportedLocales: [Locale('az'), Locale('ru'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(body: SingleChildScrollView(child: ListingForm())))));
    await tester.pump();
    String lbl(String k) => l.up('${l.t(k)} *');
    expect(find.text(lbl('ccLbl')), findsOneWidget);
    expect(find.text(lbl('fuelSystemLbl')), findsOneWidget);
    expect(find.text(lbl('voltageLbl')), findsNothing);
    await tester.tap(find.text(l.t('tileElectric')));
    await tester.pump();
    expect(find.text(lbl('ccLbl')), findsNothing);
    expect(find.text(lbl('powerKwLbl')), findsOneWidget);
    expect(find.text(lbl('voltageLbl')), findsOneWidget);
    expect(find.text(lbl('capacityLbl')), findsOneWidget);
    expect(find.text(lbl('batteryTypeLbl')), findsOneWidget);
    expect(find.text(lbl('rangeLbl')), findsOneWidget);
    expect(find.text(l.up(l.t('chargerLbl'))), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('listing form: make first, then a model of that make, or typed by hand', (tester) async {
    const l = L10n('az');
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
            locale: Locale('az'),
            supportedLocales: [Locale('az'), Locale('ru'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(body: SingleChildScrollView(child: ListingForm())))));
    await tester.pumpAndSettle();
    String lbl(String k) => l.up('${l.t(k)} *');
    expect(find.text(lbl('brandLbl')), findsOneWidget);
    expect(find.text(lbl('modelLbl')), findsNothing, reason: 'model comes after the make');

    await tester.tap(find.text(l.t('pickBrand')));
    await tester.pumpAndSettle();
    expect(find.text(l.up(l.t('popularBrands'))), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'yam');
    await tester.pumpAndSettle();
    expect(find.text('Honda'), findsNothing);
    await tester.tap(find.text('Yamaha'));
    await tester.pumpAndSettle();
    expect(find.text('Yamaha'), findsOneWidget);
    expect(find.text(lbl('modelLbl')), findsOneWidget);

    await tester.tap(find.text(l.t('pickModel')));
    await tester.pumpAndSettle();
    expect(find.text('CB125F'), findsNothing, reason: 'only models of the picked make');
    await tester.tap(find.text('MT-07'));
    await tester.pumpAndSettle();
    expect(find.text('MT-07'), findsOneWidget);

    // "Other model" turns the model into a text field.
    await tester.tap(find.text('MT-07'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.t('otherModel')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, l.t('modelHint')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SOS form opens with the mini map and my-location button', (tester) async {
    const l = L10n('az');
    tester.view.physicalSize = const Size(390 * 3, 1800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SosFormSheet())))));
    await tester.pump();
    expect(find.byType(PinPicker), findsOneWidget);
    expect(find.text(l.t('myPlaceBtn')), findsOneWidget);
    // No GPS fix in tests: the picker waits for one instead of guessing.
    expect(find.text(l.t('locating')), findsWidgets);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('map pins render off screen to bitmaps at device resolution', (tester) async {
    final theme = YmTheme.light;
    await tester.runAsync(() async {
      for (final (pin, size) in [
        (const SosPin(), const Size(68, 68)),
        (const MasterPin(selected: true), const Size(40, 40)),
        (const DestPin(), const Size(44, 44)),
      ]) {
        final png = await renderPinPng(pin, size, 3, theme);
        final codec = await ui.instantiateImageCodec(png);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, (size.width * 3).round());
        expect(frame.image.height, (size.height * 3).round());
        frame.image.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });

  group('Billing (Google Play)', () {
    test('page is live while Google covers the period', () {
      final soon = DateTime.now().add(const Duration(days: 3));
      final past = DateTime.now().subtract(const Duration(days: 1));
      expect(Subscription(kind: 'tow', status: 'active', paidUntil: soon).live, isTrue);
      expect(Subscription(kind: 'tow', status: 'grace', paidUntil: soon).live, isTrue);
      expect(Subscription(kind: 'tow', status: 'canceled', paidUntil: soon).live, isTrue);
      expect(Subscription(kind: 'tow', status: 'canceled', paidUntil: soon).ending, isTrue);
      expect(Subscription(kind: 'tow', status: 'active', paidUntil: soon, autoRenew: true).ending, isFalse);
      expect(Subscription(kind: 'tow', status: 'active', paidUntil: past).live, isFalse);
      expect(Subscription(kind: 'tow', status: 'on_hold', paidUntil: soon).live, isFalse);
      expect(Subscription(kind: 'tow', status: 'on_hold', paidUntil: soon).paymentIssue, isTrue);
      expect(const Subscription(kind: 'tow').live, isFalse);
    });
    test('trial periods read naturally', () {
      expect(periodText(const L10n('ru'), 'P1M'), '1 месяц');
      expect(periodText(const L10n('ru'), 'P7D'), '7 дней');
      expect(periodText(const L10n('en'), 'P2W'), '2 weeks');
      expect(periodText(const L10n('az'), 'P1M'), '1 ay');
    });
    test('VIP is time-boxed and a boost counts as freshly posted', () {
      final old = DateTime.now().subtract(const Duration(days: 20));
      final l = Listing(id: 'x', title: 't', city: 'c', priceAzn: 1, year: 2020, mileage: 0, type: 'moto', createdAt: old);
      expect(l.vip, isFalse);
      expect(l.copyWith(vipUntil: DateTime.now().add(const Duration(hours: 1))).vip, isTrue);
      expect(l.copyWith(vipUntil: DateTime.now().subtract(const Duration(hours: 1))).vip, isFalse);
      final bumped = l.copyWith(bumpedAt: DateTime.now());
      expect(bumped.sortAt.isAfter(old), isTrue);
      expect(bumped.title, 't');
    });
    test('preview purchases stack VIP days and refund a missing listing', () async {
      final id = Demo.listings.first.id;
      final before = Demo.listings.first.vipUntil;
      expect(await Repo.simulatePurchase(PlayIds.vip7, id), BuyResult.done);
      final after = Demo.listings.firstWhere((e) => e.id == id).vipUntil!;
      expect(after.difference(before ?? DateTime.now()).inDays, greaterThanOrEqualTo(6));
      expect(await Repo.simulatePurchase(PlayIds.vip7, 'gone'), BuyResult.refunded);
    });
  });

  testWidgets('paywall leads with the Google Play trial and opens the page in preview', (tester) async {
    const l = L10n('ru');
    tester.view.physicalSize = const Size(390 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: 'ru')))],
      child: const MaterialApp(home: SubscriptionScreen(kind: 'mechanic')),
    ));
    await tester.pumpAndSettle();
    expect(find.text(l.f('billTrialHero', {'period': '1 месяц'})), findsOneWidget);
    expect(find.textContaining('19,99 ₼'), findsOneWidget);
    expect(find.text(l.t('billFineTrial')), findsOneWidget);
    await tester.tap(find.text(l.f('billCtaTrial', {'period': '1 месяц'})));
    await tester.pumpAndSettle();
    expect(find.text(l.t('billOpened_mechanic')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('promote sheet sells VIP for a listing in preview', (tester) async {
    const l = L10n('en');
    tester.view.physicalSize = const Size(390 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final e = Demo.listings.last;
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: 'en')))],
      child: MaterialApp(home: Scaffold(body: PromoteListingSheet(listing: e))),
    ));
    await tester.pumpAndSettle();
    expect(find.text(l.t('vip30')), findsOneWidget);
    expect(find.text('1,00 ₼'), findsOneWidget);
    await tester.tap(find.text(l.t('vip30')));
    await tester.pumpAndSettle();
    expect(Demo.listings.firstWhere((x) => x.id == e.id).vip, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('boost: 30 days above the feed for 1 ₼ (preview)', (tester) async {
    const l = L10n('ru');
    tester.view.physicalSize = const Size(360 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final e = Demo.listings.first;
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: 'ru')))],
      child: MaterialApp(home: Scaffold(body: PromoteListingSheet(listing: e))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.f('boostCta', {'price': '1,00 ₼'})));
    await tester.pumpAndSettle();
    final after = Demo.listings.firstWhere((x) => x.id == e.id);
    expect(after.boosted, isTrue);
    expect(after.boostUntil!.difference(DateTime.now()).inDays, greaterThanOrEqualTo(29));
    expect(tester.takeException(), isNull);
  });
}
