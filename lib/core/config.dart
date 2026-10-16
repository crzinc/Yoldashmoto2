import 'package:flutter/foundation.dart';

/// Build-time configuration (`--dart-define` / `--dart-define-from-file`).
/// See DEPLOY.md for the full list and where each value comes from.
class AppConfig {
  // Backend.
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Map tiles. With a MapTiler key tiles go through MapTiler; without one
  // the public OSM / Esri servers are used (development only — their usage
  // policies forbid production traffic).
  static const mapTilerKey = String.fromEnvironment('MAPTILER_KEY');

  /// Optional OSRM-compatible routing base for road routes inside the app.
  /// Empty = straight line + estimated ETA (turn-by-turn opens in Waze /
  /// Google Maps anyway).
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

  /// What a production build is missing (empty = ready).
  static List<String> releaseProblems({required bool backendReady}) => [
        if (!backendReady) 'SUPABASE_URL / SUPABASE_ANON_KEY',
      ];
}
