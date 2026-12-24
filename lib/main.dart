import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import 'app.dart';
import 'core/backend.dart';
import 'core/demo.dart';
import 'core/config.dart';
import 'core/maps_loader.dart';
import 'core/notify.dart';
import 'core/prefs.dart';
import 'core/push.dart';
import 'core/repo.dart';
import 'core/store.dart';
import 'core/telemetry.dart';
import 'features/garage_history_profile.dart' show endSession;
import 'features/social_login.dart';

Future<void> main() => runWithTelemetry(_main);

Future<void> _main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web: Google Maps JS API loads while the rest starts up.
  final webMaps = kIsWeb ? loadWebMaps(AppConfig.mapsWebKey) : Future<void>.value();
  // Independent start-up work runs side by side instead of one after another.
  final startup = Future.wait([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    initLocalNotif(),
    initPush(),
  ]);
  final prefs = SharedPreferences.getInstance();

  // Secrets: --dart-define is the source of truth for release builds
  // (flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...).
  // .env.local is a dev-only fallback.
  var url = AppConfig.supabaseUrl;
  var key = AppConfig.supabaseAnonKey;
  if ((url.isEmpty || key.isEmpty) && !kReleaseMode) {
    try {
      await dotenv.load(fileName: '.env.local');
      url = dotenv.maybeGet('SUPABASE_URL') ?? '';
      key = dotenv.maybeGet('SUPABASE_ANON_KEY') ?? '';
    } catch (_) {}
  }
  if (url.startsWith('https://') && key.isNotEmpty && !url.contains('xyzcompany')) {
    try {
      await Supabase.initialize(url: url, publishableKey: key);
    } catch (e, st) {
      reportError(e, st, 'supabase.init');
    }
  }

  // A release build must never fall back to the offline demo (fake
  // mechanics, fake phone numbers) — fail loudly instead.
  final problems = AppConfig.releaseProblems(backendReady: hasSupabase);
  if (kReleaseMode && problems.isNotEmpty) {
    runApp(_ConfigErrorApp(problems));
    return;
  }

  // ── Restore local state ──
  final sp = await prefs;
  final settings = Settings(
    lang: sp.getString(Prefs.lang) ?? _deviceLang(),
    themeMode: switch (sp.getString(Prefs.theme)) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
    sosRadiusKm: sp.getDouble(Prefs.radius) ?? 5,
    visibleOnMap: sp.getBool(Prefs.visible) ?? true,
    crashOn: sp.getBool(Prefs.crashOn) ?? true,
  );
  Demo.lang = settings.lang;

  // Session: start instantly from the cached state; the server profile
  // (role / is_admin / blocked are server truth) is applied right after
  // the first frame by [_AuthWatcher], so a slow network never shows a
  // blank screen.
  final loggedIn = hasSupabase ? sb.auth.currentSession != null : (sp.getBool(Prefs.loggedIn) ?? false);
  final role = roleFrom(sp.getString(Prefs.role));
  final favs = (sp.getStringList(Prefs.favs) ?? const <String>[]).toSet();
  if (loggedIn) setTelemetryUser(myUid);

  await webMaps;
  await startup;
  runApp(ProviderScope(
    overrides: [
      settingsProvider.overrideWith((ref) => SettingsN(settings)),
      sessionProvider.overrideWith((ref) => SessionN(Session(loggedIn: loggedIn, role: role))),
      profileNameProvider.overrideWith((ref) => sp.getString(Prefs.name) ?? ''),
      profilePhoneProvider.overrideWith((ref) => sp.getString(Prefs.phone) ?? ''),
      profileUsernameProvider.overrideWith((ref) => sp.getString(Prefs.username) ?? ''),
      profileRidingProvider.overrideWith((ref) => sp.getString(Prefs.riding) ?? 'personal'),
      respondedSosProvider.overrideWith((ref) => (sp.getStringList(Prefs.responded) ?? const <String>[]).toSet()),
      emergencyContactsProvider.overrideWith((ref) => sp.getStringList(Prefs.contacts) ?? const []),
      favoritesProvider.overrideWith((ref) => favs),
      selectedBikeProvider.overrideWith((ref) => sp.getString(Prefs.bike)),
      offlineQueueProvider.overrideWith((ref) {
        final q = OfflineQueueN(sp.getStringList(Prefs.offline) ?? const []);
        // Persist the outbox across restarts.
        q.addListener((v) => Prefs.setList(Prefs.offline, v), fireImmediately: false);
        return q;
      }),
    ],
    child: const _AuthWatcher(child: YoldashApp()),
  ));
}

String _deviceLang() {
  final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  return const ['az', 'ru', 'en'].contains(code) ? code : 'az';
}

/// Mirrors Supabase auth events (expiry, sign-out elsewhere) into the session.
class _AuthWatcher extends ConsumerStatefulWidget {
  final Widget child;
  const _AuthWatcher({required this.child});
  @override
  ConsumerState<_AuthWatcher> createState() => _AuthWatcherState();
}

class _AuthWatcherState extends ConsumerState<_AuthWatcher> {
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    if (!hasSupabase) return;
    _sub = sb.auth.onAuthStateChange.listen((ev) {
      if (ev.event == AuthChangeEvent.signedIn) {
        setTelemetryUser(myUid);
        unawaited(finishSocialSignIn(ref));
      }
      if (ev.event == AuthChangeEvent.signedOut) {
        setTelemetryUser(null);
        if (ref.read(sessionProvider).loggedIn) ref.read(sessionProvider.notifier).logout();
      }
    }, onError: (Object e) => socialSignInFailed(ref, e));
    if (ref.read(sessionProvider).loggedIn) unawaited(_syncProfile());
  }

  /// Applies the server profile after start (role, admin flag, block).
  Future<void> _syncProfile() async {
    final row = await Backend.fetchProfile().timeout(const Duration(seconds: 10), onTimeout: () => null);
    if (!mounted || row == null) return;
    if (row['blocked'] == true) {
      await endSession(ref);
      return;
    }
    final name = row['name'] as String?;
    final phone = row['phone'] as String?;
    final riding = row['riding_type'] as String?;
    if (name != null) {
      ref.read(profileNameProvider.notifier).state = name;
      unawaited(Prefs.setStr(Prefs.name, name));
    }
    if (phone != null) {
      ref.read(profilePhoneProvider.notifier).state = phone;
      unawaited(Prefs.setStr(Prefs.phone, phone));
    }
    if (riding != null) ref.read(profileRidingProvider.notifier).state = riding;
    final username = row['username'] as String?;
    if (username != null) {
      ref.read(profileUsernameProvider.notifier).state = username;
      unawaited(Prefs.setStr(Prefs.username, username));
    }
    ref.read(profilePhotoProvider.notifier).state = row['photo_url'] as String?;
    ref.read(profileBioProvider.notifier).state = (row['bio'] as String?) ?? '';
    ref.read(profileGalleryProvider.notifier).state = (row['photos'] as List?)?.cast<String>() ?? const [];
    ref
        .read(sessionProvider.notifier)
        .login(roleFrom(row['role'] as String?), admin: row['is_admin'] == true, setup: row['needs_setup'] == true);
    // Contacts were device-only before; make sure the server has them.
    final local = ref.read(emergencyContactsProvider);
    final remote = (row['emergency_contacts'] as List?)?.cast<String>() ?? const [];
    if (local.isNotEmpty && remote.isEmpty) {
      unawaited(Backend.saveEmergencyContacts(local));
    } else if (remote.isNotEmpty) {
      ref.read(emergencyContactsProvider.notifier).state = remote;
      unawaited(Prefs.setList(Prefs.contacts, remote));
    }
    try {
      final favs = await Repo.favorites().timeout(const Duration(seconds: 8));
      if (mounted) ref.read(favoritesProvider.notifier).state = {...ref.read(favoritesProvider), ...favs};
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shown by a release build that was compiled without its configuration.
class _ConfigErrorApp extends StatelessWidget {
  final List<String> missing;
  const _ConfigErrorApp(this.missing);
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 16),
                const Text('YoldashMoto is temporarily unavailable.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Text('Build configuration missing: ${missing.join(', ')}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.grey)),
              ]),
            ),
          ),
        ),
      );
}
