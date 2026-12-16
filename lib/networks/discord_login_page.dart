import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:webview_flutter/webview_flutter.dart';

import 'browser_user_agent.dart';
import 'linux_web_window.dart';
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

/// Unter Linux gibt es den Kanal `DsToken` von webview_flutter nicht; dort
/// reicht dieser Vorsatz die Werte über die Brücke des Webfensters weiter.
const _linuxChannelScript = r'''
if (!window.DsToken) {
  window.DsToken = {
    postMessage: function (value) {
      window.desktopWebview.postMessage('DsToken', value);
    },
  };
}
''';

/// Der Nutzer-Token aus einem gemeldeten Authorization-Wert, sonst null.
/// Nutzer-Token: drei Teile, der erste ist die Nutzer-ID in Base64.
String? discordUserToken(String value) {
  final token = value.trim();
  final parts = token.split('.');
  if (parts.length != 3 || token.contains(' ')) return null;
  try {
    final id = utf8.decode(base64Url.decode(base64Url.normalize(parts.first)));
    if (int.tryParse(id) == null) return null;
  } catch (_) {
    return null;
  }
  return token;
}

/// Ob der Haken in die Seite [uri] gehört: die Discord-App nach der
/// Anmeldung, nicht die Anmeldeseite selbst.
bool _isDiscordApp(Uri? uri) =>
    uri != null &&
    uri.host == 'discord.com' &&
    (uri.path.startsWith('/channels') || uri.path.startsWith('/app'));

/// Anmeldefenster für Discord.
///
/// Öffnet discord.com/login in einer frischen Webansicht, fängt nach der
/// Anmeldung den Token ab, löscht alles, was die Webansicht gespeichert hat,
/// und gibt den Token zurück. Abgemeldet wird dabei nicht, der Token bleibt
/// also gültig, bis jemand die Sitzung in Discord beendet oder das Passwort
/// ändert.
class DiscordLoginPage extends StatefulWidget {
  const DiscordLoginPage({super.key});

  // Linux hat keine eingebettete Webansicht, dort ein eigener State mit
  // Webfenster; der Zweig hängt nur an der Plattform.
  @override
  // ignore: no_logic_in_create_state
  State<DiscordLoginPage> createState() => PlatformInfos.isLinux
      ? _DiscordLoginLinuxState()
      : _DiscordLoginPageState();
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
    if (!_isDiscordApp(url == null ? null : Uri.tryParse(url))) return;
    try {
      await _controller?.runJavaScript(_hookScript);
    } catch (_) {
      // Seite noch nicht so weit, beim nächsten Durchlauf wieder.
    }
  }

  Future<void> _onToken(String value) async {
    if (_done) return;
    final token = discordUserToken(value);
    if (token == null) return;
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

/// Linux: dieselbe Anmeldung in einem eigenen Webfenster
/// (linux_web_window.dart). Statt des Kanals von webview_flutter meldet der
/// Haken den Token über `window.desktopWebview.postMessage`.
class _DiscordLoginLinuxState
    extends LinuxLoginWindowState<DiscordLoginPage, String> {
  Timer? _timer;

  @override
  String title(L10n l10n) => l10n.networkLoginDiscordTitle;

  @override
  Future<LinuxWebWindow> openWindow() async {
    final title = L10n.of(context).networkLoginDiscordTitle;
    await WebCookies.clear();
    final window = await LinuxWebWindow.open(
      'https://discord.com/login',
      title: title,
    );
    window.webview.addJavaScriptHandler('DsToken', (data, origin) {
      if (origin != 'https://discord.com' || data is! String) return;
      final token = discordUserToken(data);
      if (token == null) return;
      _timer?.cancel();
      finish(token, cleanUp: WebCookies.clear);
    });
    // Wie auf dem Mac: Discord lädt nach der Anmeldung keine neue Seite.
    _timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _injectHook(window),
    );
    return window;
  }

  Future<void> _injectHook(LinuxWebWindow window) async {
    if (done || window.isClosed) return;
    if (!_isDiscordApp(await window.currentUrl())) return;
    try {
      await window.evaluate('$_linuxChannelScript\n$_hookScript');
    } catch (_) {
      // Seite noch nicht so weit, beim nächsten Durchlauf wieder.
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
