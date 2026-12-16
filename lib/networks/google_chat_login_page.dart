import 'dart:async';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'browser_user_agent.dart';
import 'web_cookies.dart';

/// Die Cookies, die mautrix-googlechat für `login-cookie` braucht.
const _neededCookies = ['COMPASS', 'SSID', 'SID', 'OSID', 'HSID'];

const _googleDomains = {
  '.google.com',
  'google.com',
  'chat.google.com',
  '.chat.google.com',
};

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

  @override
  State<GoogleChatLoginPage> createState() => _GoogleChatLoginPageState();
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
      final found = <String, String>{};
      for (final name in _neededCookies) {
        final matching = cookies
            .where((c) => c.name == name && _googleDomains.contains(c.domain))
            .toList();
        if (matching.isEmpty) return;
        // Bei mehreren COMPASS-Cookies den mit Pfad "/" (Hinweis der Bridge-Doku).
        matching.sort(
          (a, b) => (a.path == '/' ? 0 : 1).compareTo(b.path == '/' ? 0 : 1),
        );
        found[name.toLowerCase()] = matching.first.value;
      }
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
