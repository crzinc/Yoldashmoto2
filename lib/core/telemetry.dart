import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'config.dart';

bool get _sentryOn => AppConfig.sentryDsn.isNotEmpty;

/// Records an unexpected failure (Sentry when configured, console in debug).
/// Use instead of silently swallowing errors that mean something broke.
void reportError(Object error, [StackTrace? stack, String? where]) {
  if (kDebugMode) debugPrint('⚠ ${where ?? 'error'}: $error');
  if (_sentryOn) {
    unawaited(Sentry.captureException(error,
        stackTrace: stack, withScope: where == null ? null : (s) => s.setTag('where', where)));
  }
}

/// Starts the app with crash reporting around it.
Future<void> runWithTelemetry(Future<void> Function() body) async {
  if (!_sentryOn) {
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      reportError(d.exception, d.stack, 'flutter');
    };
    PlatformDispatcher.instance.onError = (e, st) {
      reportError(e, st, 'platform');
      return true;
    };
    await body();
    return;
  }
  await SentryFlutter.init(
    (o) {
      o.dsn = AppConfig.sentryDsn;
      o.environment = AppConfig.env;
      o.sendDefaultPii = false;
      o.tracesSampleRate = 0.1;
      o.attachScreenshot = false;
    },
    appRunner: body,
  );
}

/// Attach / clear the signed-in user id (no phone, no name).
void setTelemetryUser(String? id) {
  if (!_sentryOn) return;
  Sentry.configureScope((s) => s.setUser(id == null ? null : SentryUser(id: id)));
}
