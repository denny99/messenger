import 'dart:async';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'browser_user_agent.dart';
import 'linux_web_window.dart';
import 'web_cookies.dart';

/// Die Cookies, die mautrix-googlechat für `login-cookie` braucht.
const _neededCookies = ['COMPASS', 'SSID', 'SID', 'OSID', 'HSID'];

const _googleDomains = {
  '.google.com',
  'google.com',
  'chat.google.com',
  '.chat.google.com',
};

/// Die Cookies für `login-cookie` aus [cookies] (Schlüssel klein
/// geschrieben), oder null, solange einer fehlt.
Map<String, String>? googleChatLoginCookies(List<WebCookie> cookies) {
  final found = <String, String>{};
  for (final name in _neededCookies) {
    final matching = cookies
        .where((c) => c.name == name && _googleDomains.contains(c.domain))
        .toList();
    if (matching.isEmpty) return null;
    // Bei mehreren COMPASS-Cookies den mit Pfad "/" (Hinweis der Bridge-Doku).
    matching.sort(
      (a, b) => (a.path == '/' ? 0 : 1).compareTo(b.path == '/' ? 0 : 1),
    );
    found[name.toLowerCase()] = matching.first.value;
  }
  return found;
}

/// Linux: läuft in der Google-Anmeldung vor jedem Seitenaufruf, wie
/// `hidePasskeysScript` in macos/Runner/MainFlutterWindow.swift. Ohne
/// WebAuthn bietet Google das Passwort an, statt auf einen Passkey zu warten.
const _hidePasskeysScript = '''
delete window.PublicKeyCredential;
if (navigator.credentials) {
  const unavailable = () => Promise.reject(new DOMException('', 'NotAllowedError'));
  navigator.credentials.get = unavailable;
  navigator.credentials.create = unavailable;
}
''';

/// Anmeldefenster für Google Chat.
///
/// Öffnet chat.google.com in einer frischen Webansicht. Sobald die Anmeldung
/// durch ist, liest es die Cookies, löscht alles, was die Webansicht
/// gespeichert hat, und gibt die Cookies als Map zurück (Schlüssel klein
/// geschrieben). Das Löschen entspricht dem Schließen eines privaten Fensters:
/// Liefe die Sitzung hier weiter, tauschte Google die Cookies aus und die der
/// Bridge würden ungültig.
class GoogleChatLoginPage extends StatefulWidget {
  const GoogleChatLoginPage({super.key});

  // Linux hat keine eingebettete Webansicht, dort ein eigener State mit
  // Webfenster; der Zweig hängt nur an der Plattform.
  @override
  // ignore: no_logic_in_create_state
  State<GoogleChatLoginPage> createState() => PlatformInfos.isLinux
      ? _GoogleChatLoginLinuxState()
      : _GoogleChatLoginPageState();
}

class _GoogleChatLoginPageState extends State<GoogleChatLoginPage> {
  WebViewController? _controller;
  Timer? _timer;
  bool _done = false;
  bool _checking = false;

  /// Kein Anmeldefenster auf diesem Gerät.
  bool _unsupported = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      // Frisch anfangen wie in einem privaten Fenster.
      await WebCookies.clear();
    } on MissingPluginException {
      setState(() => _unsupported = true);
      return;
    }
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // Mit dem Kennzeichen der eingebetteten Webansicht lehnt Google die
      // Anmeldung gern ab („Browser nicht sicher“), als Browser klappt sie.
      ..setUserAgent(browserUserAgent)
      ..setNavigationDelegate(
        NavigationDelegate(onPageFinished: (_) => _checkCookies()),
      );
    final platform = controller.platform;
    if (platform is WebKitWebViewController) {
      try {
        await WebCookies.hidePasskeys(platform.webViewIdentifier);
      } on PlatformException catch (e) {
        // Ohne Skript geht die Anmeldung weiter, nur nicht mit Passkey.
        Logs().w('Passkeys in der Google-Anmeldung nicht ausgeblendet', e);
      }
    }
    await controller.loadRequest(Uri.parse('https://chat.google.com/'));
    if (!mounted) return;
    setState(() => _controller = controller);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _checkCookies());
  }

  Future<void> _checkCookies() async {
    if (_done || _checking || !mounted) return;
    _checking = true;
    try {
      final url = await _controller?.currentUrl();
      if (url == null || Uri.tryParse(url)?.host != 'chat.google.com') return;
      final cookies = await WebCookies.all('https://chat.google.com/');
      final found = googleChatLoginCookies(cookies);
      if (found == null) return;
      _done = true;
      _timer?.cancel();
      await WebCookies.clear();
      if (mounted) Navigator.of(context).pop(found);
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Abgebrochen: keine halbe Sitzung liegen lassen.
    if (!_done && !_unsupported) WebCookies.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final l10n = L10n.of(context);
    final error = _unsupported ? l10n.networkLoginWindowUnsupported : null;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.networkLoginGoogleChatTitle)),
      body: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error, textAlign: TextAlign.center),
              ),
            )
          : controller == null
          ? const Center(child: CircularProgressIndicator.adaptive())
          : WebViewWidget(controller: controller),
    );
  }
}

/// Linux: dieselbe Anmeldung in einem eigenen Webfenster
/// (linux_web_window.dart). Die Cookies liest das Fenster selbst, auch die
/// HttpOnly-Cookies; WebKitGTK nennt dabei die, die an die offene Seite
/// gehen, daher erst lesen, wenn chat.google.com offen ist.
class _GoogleChatLoginLinuxState
    extends LinuxLoginWindowState<GoogleChatLoginPage, Map<String, String>> {
  Timer? _timer;
  bool _checking = false;

  @override
  String title(L10n l10n) => l10n.networkLoginGoogleChatTitle;

  @override
  Future<LinuxWebWindow> openWindow() async {
    final title = L10n.of(context).networkLoginGoogleChatTitle;
    // Frisch anfangen wie in einem privaten Fenster.
    await WebCookies.clear();
    final window = await LinuxWebWindow.open(
      'https://chat.google.com/',
      title: title,
      scripts: const [_hidePasskeysScript],
    );
    _timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkCookies(window),
    );
    return window;
  }

  Future<void> _checkCookies(LinuxWebWindow window) async {
    if (done || _checking || window.isClosed) return;
    _checking = true;
    try {
      final url = await window.currentUrl();
      if (url?.host != 'chat.google.com') return;
      final found = googleChatLoginCookies(await window.cookies());
      if (found == null) return;
      _timer?.cancel();
      await finish(found, cleanUp: WebCookies.clear);
    } catch (e) {
      // Fenster gerade zu oder Seite im Wechsel, beim nächsten Mal wieder.
      Logs().v('Cookies im Google-Fenster nicht gelesen', e);
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Abgebrochen: keine halbe Sitzung liegen lassen.
    if (!done) {
      WebCookies.clear().catchError(
        (Object e) => Logs().w('Webspeicher nicht geleert', e),
      );
    }
    super.dispose();
  }
}
