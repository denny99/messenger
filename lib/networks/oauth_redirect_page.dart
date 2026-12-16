import 'package:fluffychat/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Logs;
import 'package:webview_flutter/webview_flutter.dart';

import 'browser_user_agent.dart';

/// Ob [url] die Umleitung einer OAuth-Anmeldung auf den eigenen Rechner ist
/// (Desktop-Client mit Loopback-Adresse, so bei der Mail-Bridge für Gmail).
bool isLoopbackRedirect(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'http') return false;
  return uri.host == '127.0.0.1' || uri.host == 'localhost';
}

/// Öffnet eine OAuth-Anmeldung (Google) in einer Webansicht und gibt die
/// Adresse zurück, auf die der Anbieter nach dem Zulassen umleitet
/// (`http://127.0.0.1:<port>/…?code=…`). Diese Seite lädt nie: Sie zeigt auf
/// den Pi, nicht auf dieses Gerät; die App fängt sie vorher ab.
class OAuthRedirectPage extends StatefulWidget {
  final String url;
  const OAuthRedirectPage({super.key, required this.url});

  @override
  State<OAuthRedirectPage> createState() => _OAuthRedirectPageState();
}

class _OAuthRedirectPageState extends State<OAuthRedirectPage> {
  WebViewController? _controller;

  /// Kein Anmeldefenster auf diesem Gerät.
  bool _unsupported = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    try {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        // Google lehnt die eingebettete Webansicht sonst gern ab.
        ..setUserAgent(browserUserAgent)
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              if (!isLoopbackRedirect(request.url)) {
                return NavigationDecision.navigate;
              }
              if (!_done) {
                _done = true;
                Navigator.of(context).pop(request.url);
              }
              return NavigationDecision.prevent;
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.url));
    } catch (e) {
      Logs().w('Webansicht für die Anmeldung nicht verfügbar', e);
      _unsupported = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(L10n.of(context).signIn),
      ),
      body: controller == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _unsupported
                      ? L10n.of(context).networkLoginWindowUseBrowser
                      : '',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : WebViewWidget(controller: controller),
    );
  }
}
