import 'maps_loader_stub.dart' if (dart.library.js_interop) 'maps_loader_web.dart' as impl;

/// Web only: Google Maps JavaScript API is loaded and the map can be shown.
bool webMapsLoaded = false;

/// Loads the Google Maps JS API on web with [key] (no-op elsewhere), so the
/// key comes from config/prod.json instead of being pasted into index.html.
Future<void> loadWebMaps(String key) async {
  if (key.isEmpty) return;
  webMapsLoaded = await impl.loadMapsScript(key);
}
