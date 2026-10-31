import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'backend.dart';

final _plugin = FlutterLocalNotificationsPlugin();
int _seq = 0;

/// Route requested by tapping a notification; the app shell navigates.
final notifRoute = ValueNotifier<String?>(null);

Future<void> initLocalNotif() async {
  if (kIsWeb) return;
  const init = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    ),
  );
  try {
    await _plugin.initialize(init,
        onDidReceiveNotificationResponse: (r) {
      final p = r.payload;
      if (p != null && p.startsWith('/')) notifRoute.value = p;
    });
    // Cold start from a notification tap.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final p = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        p != null &&
        p.startsWith('/')) {
      notifRoute.value = p;
    }
  } catch (_) {}
  // Android 8+: channel must exist or loud alerts are silent.
  try {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          'ym_high',
          'YoldashMoto alerts',
          description: 'SOS nearby, mechanic orders, crash alerts',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ));
  } catch (_) {}
  try {
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  } catch (_) {}
}

Future<void> _showLocal(String title, String body, String? route) async {
  if (kIsWeb) return;
  try {
    await _plugin.show(
      (_seq++ % 100000) + 1,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'ym_high',
          'YoldashMoto alerts',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          category: AndroidNotificationCategory.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      payload: route,
    );
  } catch (_) {}
}

/// Crash countdown: one loud, sticky notification so a rider whose screen is
/// off (phone in a pocket) still hears it and can cancel. Tapping it opens
/// the app on the countdown screen. Replaced, never stacked.
const _crashNotifId = 900001; // outside the _showLocal id range

Future<void> showCrashAlert(String title, String body) async {
  if (kIsWeb) return;
  try {
    await _plugin.show(
      _crashNotifId,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'ym_high',
          'YoldashMoto alerts',
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          enableVibration: true,
          ongoing: true,
          autoCancel: false,
          category: AndroidNotificationCategory.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
    );
  } catch (_) {}
}

Future<void> cancelCrashAlert() async {
  if (kIsWeb) return;
  try {
    await _plugin.cancel(_crashNotifId);
  } catch (_) {}
}

/// In-app feed entry + system notification (from widgets).
Future<void> loudPush(WidgetRef ref, String title, String body,
    {String? route}) async {
  ref.read(notifProvider.notifier).push(title, body, route: route);
  await _showLocal(title, body, route);
}

/// Same, from providers/services (Riverpod 2 `Ref`).
Future<void> loudPushRef(Ref ref, String title, String body,
    {String? route}) async {
  ref.read(notifProvider.notifier).push(title, body, route: route);
  await _showLocal(title, body, route);
}
