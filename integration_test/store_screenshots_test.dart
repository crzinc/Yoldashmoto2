// Google Play screenshots. Runs the app in local preview (demo data around
// Baku, no backend) and walks the main screens; the host script
// tool/store_screenshots.sh captures each one with `adb screencap` when the
// test prints "SHOT <name>".
//
//   tool/store_screenshots.sh            # → store/screenshots/<lang>/*.png
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:yoldashmoto/app.dart';
import 'package:yoldashmoto/core/demo.dart';
import 'package:yoldashmoto/core/models.dart';
import 'package:yoldashmoto/core/router.dart';
import 'package:yoldashmoto/core/store.dart';

const _lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'ru');
const _dark = bool.fromEnvironment('SHOT_DARK');
const _set = String.fromEnvironment('SHOT_SET');
const _baku = LatLng(40.4093, 49.8671);

/// A little more life in the preview data than the defaults.
void _seed() {
  final now = DateTime.now();
  Demo.sos
    ..clear()
    ..addAll([
      SosEvent(id: 'sx1', problemId: 'tire', point: const LatLng(40.4145, 49.8530), createdAt: now.subtract(const Duration(minutes: 4)), comment: 'Təkər deşildi', responders: 2, status: SosStatus.responded),
      SosEvent(id: 'sx2', problemId: 'fuel', point: const LatLng(40.4005, 49.8800), createdAt: now.subtract(const Duration(minutes: 11)), landmark: 'Port Baku'),
      SosEvent(id: 'sx3', problemId: 'chain', point: const LatLng(40.4220, 49.8790), createdAt: now.subtract(const Duration(minutes: 2))),
    ]);
  final m = Demo.mechanics.first;
  Demo.mechanics[0] = MechanicInfo(
      id: m.id,
      name: m.name,
      rating: m.rating,
      distKm: 0,
      kind: m.kind,
      services: m.services,
      area: m.area,
      hours: m.hours,
      phone: m.phone,
      point: m.point,
      ordersDone: m.ordersDone,
      topUntil: now.add(const Duration(days: 5)));
}

Future<void> _settle(WidgetTester t, [int seconds = 3]) async {
  for (var i = 0; i < seconds * 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester t, String name) async {
  await _settle(t, 4);
  // ignore: avoid_print
  print('SHOT $name');
  await _settle(t, 4); // the host captures meanwhile
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screenshots', (t) async {
    _seed();
    if (_set == 'social') Demo.sos.clear(); // friends' pins, not SOS cards
    // The host grants location / notification permissions meanwhile.
    await Future<void>.delayed(const Duration(seconds: 6));
    await t.pumpWidget(ProviderScope(
      overrides: [
        settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: _lang, themeMode: _dark ? ThemeMode.dark : ThemeMode.light))),
        sessionProvider.overrideWith((_) => SessionN(const Session(loggedIn: true))),
        profileNameProvider.overrideWith((_) => 'Rashad'),
        locationProvider.overrideWith((_) => _baku),
      ],
      child: const YoldashApp(),
    ));
    final router = GoRouter.of(rootNavKey.currentContext!);
    Future<void> open(String route, String name) async {
      router.go(route);
      await _shot(t, name);
    }

    await _settle(t, 8); // map tiles
    if (_set == 'social') {
      // 1.1.4: friends on the map, friends, group ride, service reminders.
      await _shot(t, 's1_mapfriends');
      await open('/friends', 's2_friends');
      await open('/ride', 's3_ride');
      // ignore: avoid_print
      print('SHOTS DONE');
      return;
    }
    await _shot(t, '1_map');
    await open('/sos/new', '2_sos');
    await open('/masters', '3_mechanics');
    await open('/tow', '4_tow');
    await open('/market', '5_market');
    await open('/listing/l1', '6_listing');
    await open('/forum', '7_forum');
    // ignore: avoid_print
    print('SHOTS DONE');
  });
}
