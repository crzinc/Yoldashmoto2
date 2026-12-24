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
import 'package:yoldashmoto/core/social.dart';
import 'package:yoldashmoto/core/store.dart';

const _lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'ru');
const _dark = bool.fromEnvironment('SHOT_DARK');
const _set = String.fromEnvironment('SHOT_SET');
const _baku = LatLng(40.4093, 49.8671);

/// 1.1.5 profiles: photos served by the host (bundled bike photos in assets/eg).
String _img(String n) => 'http://127.0.0.1:8099/$n.webp';

void _seedProfiles() {
  Demo.sos.clear();
  Demo.bikes
    ..clear()
    ..addAll([
      Bike(id: 'b1', make: 'Super Soco', model: 'TC Max', year: 2023, photoUrl: _img('tcmax-design')),
      Bike(id: 'b2', make: 'Vmoto', model: 'TSx', year: 2024, photoUrl: _img('tsx-design')),
    ]);
  Demo.parts.clear();
  for (final (i, (c, t, p, n)) in [
    ('brakes', 'Əyləc diski', 65, 'tcw-d4'),
    ('electrics', 'LED fara', 90, 'tcmax-d2'),
    ('body', 'Dəri oturacaq', 120, 'tcmax-d3'),
    ('electrics', 'Cihaz paneli', 140, 'tcw-d1'),
    ('tires', 'Ön təkər', 110, 'tsx-d4'),
    ('electrics', 'Arxa fara', 45, 'tc-d4'),
    ('other', 'Sükan dəsti', 85, 'tc-d1'),
    ('engine', 'Amortizator', 160, 'tc-susp'),
  ].indexed) {
    Demo.parts.add(Part(id: 'p$i', mechanicId: 'm1', category: c, title: t, priceAzn: p, photos: [_img(n), _img(n)], mechName: 'Kamran Usta', phone: '+994000000001', area: 'Nizami', createdAt: DateTime.now().subtract(Duration(hours: i))));
  }
}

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
    if (_set == 'profile') _seedProfiles();
    if (_set == 'social') Demo.sos.clear(); // friends' pins, not SOS cards
    // The host grants location / notification permissions meanwhile.
    await Future<void>.delayed(const Duration(seconds: 6));
    await t.pumpWidget(ProviderScope(
      overrides: [
        settingsProvider.overrideWith((_) => SettingsN(const Settings(lang: _lang, themeMode: _dark ? ThemeMode.dark : ThemeMode.light))),
        if (_set != 'profile') sessionProvider.overrideWith((_) => SessionN(const Session(loggedIn: true))),
        if (_set != 'profile') profileNameProvider.overrideWith((_) => 'Rashad'),
        locationProvider.overrideWith((_) => _baku),
        if (_set == 'profile') ...[
          profileUsernameProvider.overrideWith((_) => 'kamran_usta'),
          profileNameProvider.overrideWith((_) => 'Kamran Usta'),
          profileBioProvider.overrideWith((_) => 'Nizami, hər gün 09:00–21:00'),
          profilePhotoProvider.overrideWith((_) => _img('tsx-d1')),
          profileGalleryProvider.overrideWith((_) => [_img('tcw-d3'), _img('tssh-d3')]),
          sessionProvider.overrideWith((_) => SessionN(const Session(loggedIn: true, role: UserRole.mechanic))),
          myMechProvider.overrideWith((_) async => const MechProfile(id: 'm1', status: 'approved', kind: 'both', displayName: 'Kamran Usta', services: ['petrol'])),
          publicProfileProvider.overrideWith((_, __) async => PublicProfile(
                id: 'd1', name: 'Elvin Məmmədov', username: 'elvin', photoUrl: _img('tssh-perf'), bio: 'Bakı, hər həftəsonu yoldayam', friendState: 'friend', friends: 48,
                photos: [for (final n in ['tcw-design', 'tssh-ride', 'tcmax-ride', 'tssh-design', 'tcw-battery', 'tc-battery', 'tssh-aero']) _img(n)],
                bikes: Demo.bikes,
              )),
          friendsLiveProvider.overrideWith((_) => Stream.value([
                for (final (id, name, n, la, ln) in [
                  ('d1', 'Elvin Məmmədov', 'tssh-perf', 40.4135, 49.8590),
                  ('d2', 'Nigar Əliyeva', 'tcw-d3', 40.4030, 49.8740),
                  ('d3', 'Rauf Həsənov', 'tssh-d3', 40.4060, 49.8560),
                  ('d5', 'Kamal Quliyev', 'tcmax-design', 40.4150, 49.8770),
                ])
                  LiveRider(id: id, name: name, photoUrl: _img(n), point: LatLng(la, ln), speedKmh: 38, updatedAt: DateTime.now()),
              ])),
        ],
      ],
      child: const YoldashApp(),
    ));
    final router = GoRouter.of(rootNavKey.currentContext!);
    Future<void> open(String route, String name) async {
      router.go(route);
      await _shot(t, name);
    }

    await _settle(t, 8); // map tiles
    if (_set == 'profile') {
      // The map as a rider, without the mechanic's bar and the contacts hint.
      final box = ProviderScope.containerOf(rootNavKey.currentContext!);
      box.read(sessionProvider.notifier).login(UserRole.rider);
      await _settle(t, 1);
      final x = find.byIcon(Icons.close_rounded);
      if (x.evaluate().isNotEmpty) await t.tap(x.first);
      await _shot(t, 'p1_map');
      box.read(sessionProvider.notifier).login(UserRole.mechanic);
      await open('/profile', 'p2_parts');
      await open('/part/p0', 'p3_part');
      router.go('/map');
      await _settle(t, 1);
      router.push('/u/d1');
      await _shot(t, 'p4_rider');
      // ignore: avoid_print
      print('SHOTS DONE');
      return;
    }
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
