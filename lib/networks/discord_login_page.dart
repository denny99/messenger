import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'browser_user_agent.dart';
import 'web_cookies.dart';

/// Hängt sich in die Anfragen der Discord-Web-App und meldet den Wert des
/// Authorization-Headers über den Kanal `DsToken`. Discord legt den Token nach
/// dem Laden nicht mehr lesbar ab, schickt ihn aber mit jeder API-Anfrage mit.
const _hookScript = r'''
(function () {
  if (window.__dsTokenHook) return;
  window.__dsTokenHook = true;
  function report(value) {
    if (typeof value === 'string' && value.length > 20) DsToken.postMessage(value);
  }
  var setHeader = XMLHttpRequest.prototype.setRequestHeader;
  XMLHttpRequest.prototype.setRequestHeader = function (key, value) {
    if (String(key).toLowerCase() === 'authorization') report(value);
    return setHeader.apply(this, arguments);
  };
  var origFetch = window.fetch;
  window.fetch = function (input, init) {
    try {
      var h = init && init.headers;
      if (h) report(typeof h.get === 'function' ? h.get('Authorization') : (h.Authorization || h.authorization));
    } catch (e) {}
    return origFetch.apply(this, arguments);
  };
  try {
    var frame = document.createElement('iframe');
    frame.style.display = 'none';
    document.body.appendChild(frame);
    var stored = frame.contentWindow.localStorage.getItem('token');
    frame.remove();
    if (stored) report(JSON.parse(stored));
  } catch (e) {}
})();
''';

/// Anmeldefenster für Discord.
///
/// Öffnet discord.com/login in einer frischen Webansicht, fängt nach der
/// Anmeldung den Token ab, löscht alles, was die Webansicht gespeichert hat,
/// und gibt den Token zurück. Abgemeldet wird dabei nicht, der Token bleibt
/// also gültig, bis jemand die Sitzung in Discord beendet oder das Passwort
/// ändert.
class DiscordLoginPage extends StatefulWidget {
  const DiscordLoginPage({super.key});

  @override
  State<DiscordLoginPage> createState() => _DiscordLoginPageState();
}

class _DiscordLoginPageState extends State<DiscordLoginPage> {
  WebViewController? _controller;
  Timer? _timer;
  bool _done = false;

  /// Kein Anmeldefenster auf diesem Gerät.
  bool _unsupported = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await WebCookies.clear();
    } on MissingPluginException {
      setState(() => _unsupported = true);
      return;
    }
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(browserUserAgent)
      ..addJavaScriptChannel(
        'DsToken',
        onMessageReceived: (message) => _onToken(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(onPageFinished: (_) => _injectHook()),
      )
      ..loadRequest(Uri.parse('https://discord.com/login'));
    setState(() => _controller = controller);
    // Discord ist eine Single-Page-App: nach der Anmeldung lädt keine neue
    // Seite, also den Haken regelmäßig setzen, sobald die App läuft.
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _injectHook());
  }

  Future<void> _injectHook() async {
    if (_done || !mounted) return;
    final url = await _controller?.currentUrl();
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || uri.host != 'discord.com') return;
    if (!uri.path.startsWith('/channels') && !uri.path.startsWith('/app')) {
      return;
    }
    try {
      await _controller?.runJavaScript(_hookScript);
    } catch (_) {
      // Seite noch nicht so weit, beim nächsten Durchlauf wieder.
    }
  }

  Future<void> _onToken(String value) async {
    if (_done) return;
    final token = value.trim();
    // Nutzer-Token: drei Teile, der erste ist die Nutzer-ID in Base64.
    final parts = token.split('.');
    if (parts.length != 3 || token.contains(' ')) return;
    try {
      final id = utf8.decode(
        base64Url.decode(base64Url.normalize(parts.first)),
      );
      if (int.tryParse(id) == null) return;
    } catch (_) {
      return;
    }
    _done = true;
    _timer?.cancel();
    await WebCookies.clear();
    if (mounted) Navigator.of(context).pop(token);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_done && !_unsupported) WebCookies.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final l10n = L10n.of(context);
    final error = _unsupported ? l10n.networkLoginWindowUnsupported : null;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.networkLoginDiscordTitle)),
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
