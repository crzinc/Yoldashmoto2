import 'package:flutter/foundation.dart';

/// Build-time configuration (`--dart-define` / `--dart-define-from-file`).
/// See DEPLOY.md for the full list and where each value comes from.
class AppConfig {
  // Backend.
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Google Maps SDK keys (Google Cloud, one restricted key per platform).
  // The native side reads the same dart-defines (android/app/build.gradle.kts,
  // ios/Runner/AppDelegate.swift). Without a key the map is a placeholder.
  static const mapsAndroidKey = String.fromEnvironment('GOOGLE_MAPS_ANDROID_KEY');
  static const mapsIosKey = String.fromEnvironment('GOOGLE_MAPS_IOS_KEY');
  /// Web (Chrome): Maps JavaScript API key; falls back to the Android key.
  static const mapsWebKey = String.fromEnvironment('GOOGLE_MAPS_WEB_KEY', defaultValue: mapsAndroidKey);

  /// Optional OSRM-compatible routing base for road routes inside the app.
  /// Empty = straight line + estimated ETA (turn-by-turn opens in Waze /
  /// Google Maps anyway).
  static const routingUrl = String.fromEnvironment('ROUTING_URL');

  /// Google Play application id (subscription management links). Must match
  /// applicationId in android/app/build.gradle.kts and PLAY_PACKAGE_NAME of
  /// the `billing` function.
  static const playPackage = String.fromEnvironment('PLAY_PACKAGE_NAME', defaultValue: 'app.yoldashmoto');

  /// Public privacy policy (Google Play requires it in the store listing
  /// and inside the app).
  /// Public website: listing links shared from the app open there.
  static const siteUrl = String.fromEnvironment('SITE_URL', defaultValue: 'https://yoldashmoto-teal.vercel.app');
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL', defaultValue: 'https://crzinc.github.io/Yoldashmoto2/privacy.html');

  // Monitoring.
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');
  /// Store-screenshot build of the keyless demo: no demo badges.
  static const showcase = bool.fromEnvironment('SHOWCASE');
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
        if (mapsAndroidKey.isEmpty && defaultTargetPlatform == TargetPlatform.android) 'GOOGLE_MAPS_ANDROID_KEY',
        if (mapsIosKey.isEmpty && defaultTargetPlatform == TargetPlatform.iOS) 'GOOGLE_MAPS_IOS_KEY',
      ];
}
