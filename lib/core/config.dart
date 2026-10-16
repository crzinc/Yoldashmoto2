import 'package:flutter/foundation.dart';

/// Build-time configuration (`--dart-define` / `--dart-define-from-file`).
/// See DEPLOY.md for the full list and where each value comes from.
class AppConfig {
  // Backend.
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Phone sign-up/sign-in with SMS OTP (Supabase Phone provider + SMS
  /// gateway must be configured). Off = legacy phone→synthetic-email auth.
  static const authOtp = bool.fromEnvironment('AUTH_OTP');

  // Maps. With a MapTiler key tiles + geocoding go through MapTiler;
  // without one the public OSM / Esri endpoints are used (dev only — their
  // usage policies forbid production traffic).
  static const mapTilerKey = String.fromEnvironment('MAPTILER_KEY');

  /// OSRM-compatible routing base, e.g. https://osrm.example.com
  /// (path `/route/v1/driving/...` is appended).
  static const routingUrl = String.fromEnvironment('ROUTING_URL');

  // Monitoring.
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const env = String.fromEnvironment('APP_ENV', defaultValue: kReleaseMode ? 'production' : 'development');

  // Firebase (push). Either these values, or the native google-services.json
  // / GoogleService-Info.plist files from `flutterfire configure`.
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAndroidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  /// Public tile / routing servers are fine for development only.
  static bool get usesPublicMapServers => mapTilerKey.isEmpty || routingUrl.isEmpty;

  /// What a production build is missing (empty = ready).
  static List<String> releaseProblems({required bool backendReady}) => [
        if (!backendReady) 'SUPABASE_URL / SUPABASE_ANON_KEY',
      ];
}
