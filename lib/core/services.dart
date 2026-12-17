import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:geocoding/geocoding.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'backend.dart';
import 'config.dart';
import 'engine.dart';
import 'geo.dart';
import 'repo.dart';
import 'store.dart';

// ───────────────────────── Location ─────────────────────────

/// Single app-wide GPS stream → [locationProvider].
/// Also pushes the mechanic's position to the server while online
/// (throttled), so riders see live movement and ETA.
class LocationService {
  final Ref ref;
  StreamSubscription<Position>? _sub;
  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSeenSync = DateTime.fromMillisecondsSinceEpoch(0);
  LatLng? _lastSeenAt;
  bool _started = false;
  // Android/iOS allow one position stream per app: settings come from the
  // first subscriber. Crash detection therefore swaps this stream's
  // settings (foreground service + notification) instead of opening its own.
  LocationSettings? _background;
  Future<void> _switching = Future.value();
  final _positions = StreamController<Position>.broadcast();

  /// Every fix, for consumers other than the map (crash detection).
  Stream<Position> get positions => _positions.stream;

  LocationService(this.ref);

  /// GPS stream is live (false after a denial or when GPS was switched off).
  bool get running => _sub != null;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    if (AppConfig.showcase) {
      // Store screenshots: a fixed spot in central Baku, no GPS prompt.
      ref.read(locationProvider.notifier).state = const LatLng(40.4045, 49.8622);
      return;
    }
    if (!kIsWeb) {
      try {
        await Permission.notification.request();
      } catch (_) {}
    }
    final ok = await ensureLocationPermission();
    ref.read(locationDeniedProvider.notifier).state = !ok;
    if (!ok) {
      _started = false;
      return;
    }
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) _set(last);
    } catch (_) {}
    try {
      final p = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 12));
      _set(p);
    } catch (_) {}
    _listen();
  }

  void _listen() {
    _sub = Geolocator.getPositionStream(
      locationSettings: _background ??
          const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 8),
    ).listen(_set, onError: (_) => _onStreamError(), onDone: _onStreamError);
  }

  /// Restarts the stream with [settings] (null = plain foreground GPS).
  /// The old native listener is cancelled first, so the service and its
  /// notification really start/stop on every toggle.
  Future<void> setBackground(LocationSettings? settings) =>
      _switching = _switching.then((_) async {
        _background = settings;
        final old = _sub;
        if (old == null) return; // start() picks the settings up
        _sub = null;
        try {
          await old.cancel();
        } catch (_) {}
        if (_started) _listen();
      });

  /// GPS switched off / permission revoked while running: drop the stream
  /// so the next resume (or the ◎ button) starts it again.
  void _onStreamError() {
    unawaited(_sub?.cancel());
    _sub = null;
    _started = false;
    ref.read(locationDeniedProvider.notifier).state = true;
  }

  void _set(Position p) {
    _positions.add(p);
    final ll = LatLng(p.latitude, p.longitude);
    ref.read(locationProvider.notifier).state = ll;
    ref.read(headingProvider.notifier).state = p.heading;
    // Coarse server copy for SOS push targeting: ≤ 1 write / 5 min or 1 km.
    final moved = _lastSeenAt == null || kmBetween(_lastSeenAt!, ll) > 1;
    if (moved || DateTime.now().difference(_lastSeenSync).inMinutes >= 5) {
      _lastSeenSync = DateTime.now();
      _lastSeenAt = ll;
      unawaited(Backend.updateLastLocation(ll));
    }
    // Mechanic live position (online or on a job), ≤ 1 push / 15 s.
    final online = ref.read(mechOnlineProvider) ||
        ref.read(activeJobProvider) != null;
    if (online && DateTime.now().difference(_lastPush).inSeconds >= 15) {
      final mp = ref.read(myMechProvider).valueOrNull;
      if (mp != null) {
        _lastPush = DateTime.now();
        unawaited(Repo.pushMechanicLocation(mp.id, ll));
      }
    }
  }

  /// An online mechanic who stands still gets no GPS events (distance
  /// filter), and the server takes mechanics without a fresh position
  /// offline after 30 min. Called from the periodic refresh.
  void heartbeat() {
    final online = ref.read(mechOnlineProvider) || ref.read(activeJobProvider) != null;
    final at = ref.read(locationProvider);
    if (!online || at == null || DateTime.now().difference(_lastPush).inMinutes < 5) return;
    final mp = ref.read(myMechProvider).valueOrNull;
    if (mp == null) return;
    _lastPush = DateTime.now();
    unawaited(Repo.pushMechanicLocation(mp.id, at));
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _started = false;
  }
}

final headingProvider = StateProvider<double>((_) => 0);

final locationServiceProvider = Provider<LocationService>((ref) {
  final s = LocationService(ref);
  ref.onDispose(() => unawaited(s.stop()));
  return s;
});

/// The ◎ button / "location off" banner: opens the screen that can fix it
/// (GPS switch, or app permissions when the user chose "never ask").
Future<void> openLocationFix() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
      return;
    }
    if (await Geolocator.checkPermission() == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
    }
  } catch (_) {}
}

Future<bool> ensureLocationPermission() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    return p == LocationPermission.always ||
        p == LocationPermission.whileInUse;
  } catch (_) {
    return false;
  }
}

/// Fresh fix with a timeout; null when unavailable.
Future<Position?> currentPos() async {
  if (!await ensureLocationPermission()) return null;
  try {
    return await Geolocator.getCurrentPosition(
            locationSettings:
                const LocationSettings(accuracy: LocationAccuracy.high))
        .timeout(const Duration(seconds: 10));
  } catch (_) {
    return Geolocator.getLastKnownPosition();
  }
}

/// Why there is no GPS fix, for the SOS flow to fix it on the spot.
enum LocationIssue { none, serviceOff, denied, deniedForever }

/// Checks GPS + permission; asks for the permission when it can still be
/// asked (the system dialog). Never opens settings by itself.
Future<LocationIssue> checkLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationIssue.serviceOff;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    return switch (p) {
      LocationPermission.always || LocationPermission.whileInUse => LocationIssue.none,
      LocationPermission.deniedForever => LocationIssue.deniedForever,
      _ => LocationIssue.denied,
    };
  } catch (_) {
    return LocationIssue.denied;
  }
}

/// Street-level address of a point via the platform geocoder (no key);
/// null when offline or nothing found.
Future<String?> addressOf(LatLng p, String lang) async {
  try {
    final r = await Geocoding(locale: Locale(lang))
        .placemarkFromCoordinates(p.latitude, p.longitude)
        .timeout(const Duration(seconds: 6));
    if (r.isEmpty) return null;
    final m = r.first;
    final street = [m.thoroughfare, m.subThoroughfare].whereType<String>().where((e) => e.isNotEmpty).join(' ');
    final parts = <String>{
      if (street.isNotEmpty) street else if (m.name?.isNotEmpty == true) m.name!,
      if (m.subLocality?.isNotEmpty == true) m.subLocality!,
      if (m.locality?.isNotEmpty == true) m.locality! else if (m.administrativeArea?.isNotEmpty == true) m.administrativeArea!,
    };
    return parts.isEmpty ? null : parts.join(', ');
  } catch (_) {
    return null;
  }
}

// ───────────────────────── Crash detection ─────────────────────────

/// README §5B: speed > ~15 km/h in the last 10 s + impact > ~3.5 g.
/// Thresholds come from app_settings('crash'); defaults below.
class CrashService {
  final Ref ref;
  StreamSubscription? _accelSub;
  StreamSubscription<Position>? _posSub;
  LocationService? _loc;
  final List<(DateTime, double)> _speeds = []; // (at, km/h)
  bool _running = false;
  DateTime? _lastAlert;

  double speedThresholdKmh;
  double gThreshold;
  int countdownSec;
  Duration cooldown;

  CrashService(this.ref,
      {this.speedThresholdKmh = 15,
      this.gThreshold = 3.5,
      this.countdownSec = 15,
      this.cooldown = const Duration(seconds: 120)});

  bool get running => _running;

  void start() {
    if (_running || kIsWeb) return;
    _running = true;
    unawaited(_loadRemoteConfig());
    // Ride settings on the shared location stream keep the app alive in the
    // background (Android foreground service / iOS background location), so
    // impacts are still detected with the screen off.
    final loc = ref.read(locationServiceProvider);
    _loc = loc;
    unawaited(loc.setBackground(_rideSettings()));
    _posSub = loc.positions.listen((p) {
      final now = DateTime.now();
      _speeds.add((now, max(0, p.speed) * 3.6));
      _speeds.removeWhere((e) => now.difference(e.$1).inSeconds > 10);
      if (_speeds.length > 64) _speeds.removeRange(0, _speeds.length - 64);
    }, onError: (_) {}, cancelOnError: false);
    // An impact spike lasts 10–50 ms: the default 200 ms sampling misses it.
    _accelSub = userAccelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen((e) {
      if (e.x.isNaN || e.y.isNaN || e.z.isNaN) return;
      final g = sqrt(e.x * e.x + e.y * e.y + e.z * e.z) / 9.81;
      onImpact(g);
    }, onError: (_) {}, cancelOnError: false);
  }

  LocationSettings _rideSettings() {
    final l = ref.read(l10nProvider);
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 8,
          foregroundNotificationConfig: ForegroundNotificationConfig(
            notificationTitle: l.t('rideModeTitle'),
            notificationText: l.t('rideModeText'),
            notificationChannelName: 'Crash detection',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 8,
          activityType: ActivityType.automotiveNavigation,
          // iOS would pause updates (and suspend the app) at a stop light.
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: true,
          showBackgroundLocationIndicator: true,
        );
      default:
        return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 8);
    }
  }

  /// Exposed for tests: feeds one impact sample.
  @visibleForTesting
  void onImpact(double g) {
    try {
      if (g.isNaN || g <= gThreshold) return;
      final riding = _speeds.any((s) => s.$2 > speedThresholdKmh);
      if (!riding) return;
      final now = DateTime.now();
      if (_lastAlert != null && now.difference(_lastAlert!) < cooldown) {
        return;
      }
      _lastAlert = now;
      if (!_running || !ref.read(settingsProvider).crashOn) return;
      if (ref.read(crashAlertProvider) != true) {
        ref.read(crashAlertProvider.notifier).state = true;
      }
    } catch (_) {}
  }

  Future<void> stop() async {
    _running = false;
    try {
      await _accelSub?.cancel();
    } catch (_) {}
    try {
      await _posSub?.cancel();
    } catch (_) {}
    try {
      await _loc?.setBackground(null);
    } catch (_) {}
    _loc = null;
    _accelSub = null;
    _posSub = null;
    _speeds.clear();
  }

  @visibleForTesting
  void seedSpeedForTest(double kmh) {
    _running = true;
    _speeds.add((DateTime.now(), kmh));
  }

  Future<void> _loadRemoteConfig() async {
    final cfg = await Repo.appSetting('crash');
    if (cfg.isEmpty || !_running) return;
    final kmh = (cfg['speed_kmh'] as num?)?.toDouble();
    final g = (cfg['g'] as num?)?.toDouble();
    final cd = (cfg['cooldown_sec'] as num?)?.toInt();
    final cs = (cfg['countdown_sec'] as num?)?.toInt();
    if (kmh != null && kmh > 0) speedThresholdKmh = kmh;
    if (g != null && g > 0) gThreshold = g;
    if (cd != null && cd > 0) cooldown = Duration(seconds: cd);
    if (cs != null && cs >= 5) countdownSec = cs;
  }
}

final crashServiceProvider = Provider<CrashService>((ref) {
  final s = CrashService(ref);
  ref.onDispose(() => unawaited(s.stop()));
  return s;
});

// ───────────────────────── Matching ─────────────────────────

/// Broadcast matching (MVP §12): first to accept wins (claim_order RPC).
/// A call reaches mechanics on call (kind mobile / both) who are online
/// and serve the bike's engine; workshops are for riding over.
/// No mechanic in [searchTimeoutSec] → widen once → workshops / tow / SOS.
class MatchingService {
  static const searchTimeoutSec = 60;
  static const widenKm = 10;
  static const baseRadiusKm = 10.0;

  /// Pure helper (unit-tested), mirrors open_orders_near on the server.
  static List<Map<String, dynamic>> eligible(
    List<Map<String, dynamic>> all, {
    required double radiusKm,
    required String engine,
  }) {
    return all.where((m) {
      if (m['online'] != true) return false;
      if (m['blocked'] == true) return false;
      if (m['kind'] == 'garage') return false;
      if ((m['distKm'] as num) > radiusKm) return false;
      return servesEngine((m['services'] as List).cast<String>(), engine);
    }).toList();
  }
}

// ───────────────────────── External intents ─────────────────────────

String mapsUrl(LatLng p) =>
    'https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}';
String wazeUrl(LatLng p) =>
    'https://waze.com/ul?ll=${p.latitude},${p.longitude}&navigate=yes';
String shareLocationUrl(LatLng p) =>
    'https://maps.google.com/?q=${p.latitude},${p.longitude}';

Future<void> callPhone(String? phone) async {
  if (phone == null || phone.trim().isEmpty) return;
  final p = phone.replaceAll(RegExp(r'[^\d+]'), '');
  await launchUrl(Uri.parse('tel:$p'));
}

/// WhatsApp chat with a number (Azerbaijani local numbers get +994).
Future<void> openWhatsApp(String? phone) async {
  if (phone == null || phone.trim().isEmpty) return;
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('0')) d = '994${d.substring(1)}';
  if (d.length == 9) d = '994$d';
  await launchUrl(Uri.parse('https://wa.me/$d'), mode: LaunchMode.externalApplication);
}

/// Turn-by-turn in Waze or Google Maps. On iOS the https link would end up
/// in Safari / Apple Maps, so the Google Maps app is opened directly when
/// installed.
Future<void> openNav(LatLng p, {bool waze = false}) async {
  if (!waze && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    final app = Uri.parse('comgooglemaps://?daddr=${p.latitude},${p.longitude}&directionsmode=driving');
    try {
      if (await canLaunchUrl(app) && await launchUrl(app)) return;
    } catch (_) {}
  }
  await launchUrl(Uri.parse(waze ? wazeUrl(p) : mapsUrl(p)),
      mode: LaunchMode.externalApplication);
}

/// One SMS composer with all recipients (not N separate intents).
Future<void> smsMany(List<String> phones, String body) async {
  if (phones.isEmpty) return;
  final to = phones.map((e) => e.replaceAll(RegExp(r'[^\d+]'), '')).join(',');
  await launchUrl(Uri.parse('sms:$to?body=${Uri.encodeComponent(body)}'));
}

/// "50 123 45 67" for the +994-prefixed phone input; other numbers as-is.
String localPhone(String? e164) {
  if (e164 == null || e164.isEmpty) return '';
  final f = fmtPhone(e164);
  return f.startsWith('+994 ') ? f.substring(5) : e164;
}

String fmtPhone(String? p) {
  if (p == null) return '';
  final d = p.replaceAll(RegExp(r'\D'), '');
  if (d.length == 12 && d.startsWith('994')) {
    return '+994 ${d.substring(3, 5)} ${d.substring(5, 8)} ${d.substring(8, 10)} ${d.substring(10)}';
  }
  return p;
}

/// Whether the app runs against a real backend (vs local preview).
bool get isLive => hasSupabase;
