import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;
import 'app.dart';
import 'core/backend.dart';
import 'core/notify.dart';
import 'core/prefs.dart';
import 'core/repo.dart';
import 'core/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await initLocalNotif();

  // Secrets: --dart-define is the source of truth for release builds
  // (flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...).
  // .env.local is a dev-only fallback.
  var url = const String.fromEnvironment('SUPABASE_URL');
  var key = const String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || key.isEmpty) {
    try {
      await dotenv.load(fileName: '.env.local');
      url = dotenv.maybeGet('SUPABASE_URL') ?? '';
      key = dotenv.maybeGet('SUPABASE_ANON_KEY') ?? '';
    } catch (_) {}
  }
  if (url.startsWith('https://') && key.isNotEmpty && !url.contains('xyzcompany')) {
    try {
      await Supabase.initialize(url: url, publishableKey: key);
    } catch (_) {}
  }

  // ── Restore local state ──
  final sp = await SharedPreferences.getInstance();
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

  // Session: Supabase is the truth when configured; role/is_admin always
  // come from the server row, never from local prefs.
  var loggedIn = sp.getBool(Prefs.loggedIn) ?? false;
  var role = roleFrom(sp.getString(Prefs.role));
  var isAdmin = false;
  var name = sp.getString(Prefs.name) ?? '';
  var phone = sp.getString(Prefs.phone) ?? '';
  var riding = sp.getString(Prefs.riding) ?? 'personal';
  String? photo;
  var favs = (sp.getStringList(Prefs.favs) ?? const <String>[]).toSet();
  if (hasSupabase) {
    loggedIn = sb.auth.currentSession != null;
    if (loggedIn) {
      final row = await Backend.fetchProfile().timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (row != null) {
        if (row['blocked'] == true) {
          await Backend.signOut();
          loggedIn = false;
        }
        role = roleFrom(row['role'] as String?);
        isAdmin = row['is_admin'] == true;
        name = (row['name'] as String?) ?? name;
        phone = (row['phone'] as String?) ?? phone;
        riding = (row['riding_type'] as String?) ?? riding;
        photo = row['photo_url'] as String?;
      }
      try {
        favs = {...favs, ...await Repo.favorites().timeout(const Duration(seconds: 5))};
      } catch (_) {}
    }
  }

  runApp(ProviderScope(
    overrides: [
      settingsProvider.overrideWith((ref) => SettingsN(settings)),
      sessionProvider.overrideWith((ref) => SessionN(Session(loggedIn: loggedIn, role: role, isAdmin: isAdmin))),
      profileNameProvider.overrideWith((ref) => name),
      profilePhoneProvider.overrideWith((ref) => phone),
      profileRidingProvider.overrideWith((ref) => riding),
      profilePhotoProvider.overrideWith((ref) => photo),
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
      if (ev.event == AuthChangeEvent.signedOut && ref.read(sessionProvider).loggedIn) {
        ref.read(sessionProvider.notifier).logout();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
