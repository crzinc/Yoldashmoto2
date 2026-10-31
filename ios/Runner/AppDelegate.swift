import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let key = dartDefine("GOOGLE_MAPS_IOS_KEY"), !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  /// A Flutter --dart-define value. Info.plist carries $(DART_DEFINES):
  /// comma-separated base64 "NAME=value" entries written by the Flutter tool.
  private func dartDefine(_ name: String) -> String? {
    guard let raw = Bundle.main.object(forInfoDictionaryKey: "DartDefines") as? String else { return nil }
    for item in raw.split(separator: ",") {
      guard let data = Data(base64Encoded: String(item)),
            let pair = String(data: data, encoding: .utf8),
            let eq = pair.firstIndex(of: "=") else { continue }
      if pair[..<eq] == name { return String(pair[pair.index(after: eq)...]) }
    }
    return nil
  }
}
