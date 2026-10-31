import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<bool> loadMapsScript(String key) {
  final done = Completer<bool>();
  final script = web.HTMLScriptElement()
    ..src = 'https://maps.googleapis.com/maps/api/js?key=${Uri.encodeComponent(key)}'
    ..async = true;
  script.onload = ((web.Event _) => done.complete(true)).toJS;
  script.onerror = ((web.Event _) => done.complete(false)).toJS;
  web.document.head!.append(script);
  return done.future.timeout(const Duration(seconds: 8), onTimeout: () => false);
}
