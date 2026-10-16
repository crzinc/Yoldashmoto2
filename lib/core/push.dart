import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'backend.dart';
import 'config.dart';
import 'notify.dart';
import 'telemetry.dart';

/// Remote push (FCM / APNs via FCM). The server (`notify` Edge Function)
/// sends SOS / order alerts so they arrive while the app is closed.
/// In the foreground Realtime already shows them, so FCM stays silent there.
bool _ready = false;
StreamSubscription<String>? _refreshSub;

FirebaseOptions? _options() {
  if (AppConfig.firebaseApiKey.isEmpty || AppConfig.firebaseProjectId.isEmpty) return null;
  final appId = defaultTargetPlatform == TargetPlatform.iOS
      ? AppConfig.firebaseIosAppId
      : AppConfig.firebaseAndroidAppId;
  if (appId.isEmpty) return null;
  return FirebaseOptions(
    apiKey: AppConfig.firebaseApiKey,
    appId: appId,
    messagingSenderId: AppConfig.firebaseSenderId,
    projectId: AppConfig.firebaseProjectId,
    iosBundleId: 'app.yoldashmoto',
  );
}

Future<void> initPush() async {
  if (kIsWeb) return;
  try {
    final o = _options();
    // Without dart-defines, fall back to google-services.json / plist.
    await (o != null ? Firebase.initializeApp(options: o) : Firebase.initializeApp());
    _ready = true;
  } catch (e) {
    // Not configured yet: push is off, everything else works.
    if (kDebugMode) debugPrint('push disabled: $e');
    return;
  }
  try {
    FirebaseMessaging.onMessageOpenedApp.listen(_open);
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _open(initial);
  } catch (e, st) {
    reportError(e, st, 'push.init');
  }
}

void _open(RemoteMessage m) {
  final r = m.data['route'];
  if (r is String && r.startsWith('/')) notifRoute.value = r;
}

/// After sign-in: ask permission and bind this device to the user.
Future<void> registerPushToken() async {
  if (!_ready || myUid == null) return;
  try {
    final m = FirebaseMessaging.instance;
    await m.requestPermission(alert: true, badge: true, sound: true);
    // The `notify` function targets classic FCM registration tokens
    // (message.token), so stay on getToken/onTokenRefresh.
    // ignore: deprecated_member_use
    final t = await m.getToken();
    if (t != null) await Backend.saveDeviceToken(t);
    // ignore: deprecated_member_use
    _refreshSub ??= m.onTokenRefresh.listen((t) => unawaited(Backend.saveDeviceToken(t)));
  } catch (e, st) {
    // iOS before APNs registration completes throws; retried on next start.
    reportError(e, st, 'push.register');
  }
}

/// Before sign-out: stop pushes for the previous user on this device.
Future<void> unregisterPushToken() async {
  if (!_ready) return;
  try {
    // ignore: deprecated_member_use
    final t = await FirebaseMessaging.instance.getToken();
    if (t != null) await Backend.deleteDeviceToken(t);
  } catch (_) {}
}
