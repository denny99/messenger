import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';

/// Ein Cookie aus dem Speicher der eingebetteten Webansicht.
class WebCookie {
  final String name;
  final String value;
  final String domain;
  final String path;

  const WebCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
  });
}

/// Zugriff auf die Cookies der Webansicht (WKWebsiteDataStore.default(), unter
/// Android CookieManager).
///
/// Die Anmelde-Cookies von Google sind HttpOnly und per JavaScript nicht lesbar,
/// daher ein eigener Kanal: macos/Runner/MainFlutterWindow.swift,
/// ios/Runner/AppDelegate.swift und WebCookiesChannel.kt. Auf anderen
/// Plattformen wirft er [MissingPluginException].
///
/// Unter Linux gibt es keine eingebettete Webansicht, sondern Fenster von
/// desktop_webview_window (`linux_web_window.dart`): [clear] leert deren
/// Speicher, die Cookies liest `LinuxWebWindow.cookies` aus dem Fenster.
abstract final class WebCookies {
  static const _channel = MethodChannel('com.deltastone.chat/web_cookies');

  /// Die Cookies der Webansicht. Android nennt nur die, die an [url] gehen,
  /// mit deren Host als Domain; iPhone und Mac nennen alle.
  static Future<List<WebCookie>> all(String url) async {
    final list =
        await _channel.invokeListMethod<Map>('getAll', url) ?? const [];
    return [
      for (final map in list)
        WebCookie(
          name: map['name'] as String,
          value: map['value'] as String,
          domain: map['domain'] as String,
          path: map['path'] as String,
        ),
    ];
  }

  /// Löscht alles, was die Webansicht gespeichert hat (Cookies, Speicher, Cache).
  /// Unter Linux schließt das vorher jedes offene Webfenster.
  static Future<void> clear() => PlatformInfos.isLinux
      ? WebviewWindow.clearAll()
      : _channel.invokeMethod('clear');

  /// Nimmt der Webansicht mit [webViewIdentifier] (WebKitWebViewController)
  /// die Passkey-Schnittstelle (WebAuthn), vor jedem Seitenaufruf. In einer
  /// eingebetteten Webansicht erlaubt Apple Passkeys nur Browsern; Google
  /// wartet sonst endlos auf einen Passkey, statt das Passwort anzubieten.
  static Future<void> hidePasskeys(int webViewIdentifier) =>
      _channel.invokeMethod('hidePasskeys', webViewIdentifier);
}
