import UIKit
import Flutter
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WebCookies") {
      registerWebCookiesChannel(messenger: registrar.messenger())
    }
    
    // From https://pub.dev/packages/flutter_local_notifications#-ios-setup
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate  }
}

/// Kanal für den Netz-Login (lib/networks/web_cookies.dart): liest und löscht
/// die Cookies der eingebetteten Webansicht. Googles Anmelde-Cookies sind
/// HttpOnly und per JavaScript nicht erreichbar.
func registerWebCookiesChannel(messenger: FlutterBinaryMessenger) {
  let channel = FlutterMethodChannel(
    name: "com.deltastone.chat/web_cookies", binaryMessenger: messenger)
  channel.setMethodCallHandler { call, result in
    let store = WKWebsiteDataStore.default()
    switch call.method {
    case "getAll":
      store.httpCookieStore.getAllCookies { cookies in
        result(cookies.map {
          ["name": $0.name, "value": $0.value, "domain": $0.domain, "path": $0.path]
        })
      }
    case "clear":
      store.removeData(
        ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: Date.distantPast
      ) { result(nil) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
