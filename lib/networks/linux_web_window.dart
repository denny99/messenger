import 'dart:async';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Logs;

import 'web_cookies.dart';

/// Webansichten unter Linux.
///
/// webview_flutter hat für Linux keine Umsetzung (`WebViewController()` wirft),
/// und Flutter kann dort keine nativen Ansichten in die eigene Oberfläche
/// setzen. Stattdessen öffnet desktop_webview_window ein eigenes GTK-Fenster
/// mit WebKitGTK; die Seite in der App zeigt dazu nur einen Hinweis
/// ([WebWindowHint]).
///
/// Alle Fenster teilen sich den Standard-Speicher von WebKitGTK: Cookies nur
/// im Speicher des laufenden Prozesses, localStorage und Cache unter
/// `~/.local/share` und `~/.cache`. [WebCookies.clear] leert ihn und schließt
/// dabei jedes offene Fenster.
///
/// Das Kennzeichen (User-Agent) bleibt das von WebKitGTK: Das Plugin kann es
/// nicht ersetzen, nur etwas anhängen, und damit sähe es noch weniger nach
/// einem üblichen Browser aus.
class LinuxWebWindow {
  LinuxWebWindow._(this.webview) {
    unawaited(webview.onClose.then((_) => _closed = true));
  }

  /// Das Fenster des Plugins, etwa für Nachrichten der Seite
  /// (`window.desktopWebview.postMessage(name, data)`).
  final Webview webview;

  bool _closed = false;

  /// Öffnet ein Fenster mit [url]. [scripts] laufen in jedem neuen Dokument
  /// vor den Skripten der Seite, [onUrlRequest] entscheidet über jede
  /// Navigation der obersten Ebene (true: laden).
  static Future<LinuxWebWindow> open(
    String url, {
    String title = '',
    TitleBarOptions titleBar = const TitleBarOptions(),
    int width = 1000,
    int height = 800,
    List<String> scripts = const [],
    OnUrlRequestCallback? onUrlRequest,
  }) async {
    final webview = await WebviewWindow.create(
      configuration: CreateConfiguration(
        title: title,
        titleBar: titleBar,
        windowWidth: width,
        windowHeight: height,
      ),
    );
    final window = LinuxWebWindow._(webview);
    try {
      for (final script in scripts) {
        await webview.addScriptToExecuteOnDocumentCreated(script);
      }
      if (onUrlRequest != null) {
        await webview.setOnUrlRequestCallback(onUrlRequest);
      }
      await webview.launch(url);
    } catch (_) {
      await window.close();
      rethrow;
    }
    return window;
  }

  /// Ob das Fenster zu ist (vom Nutzer oder über [close]).
  bool get isClosed => _closed;

  /// Wird fertig, sobald das Fenster zu ist.
  Future<void> get onClose => webview.onClose;

  /// Lädt [url] im Fenster, auch dieselbe Adresse noch einmal.
  Future<void> launch(String url) => webview.launch(url);

  /// Führt [javaScript] in der Seite aus und gibt das Ergebnis zurück.
  Future<Object?> evaluate(String javaScript) =>
      webview.evaluateJavaScript(javaScript);

  /// Die Adresse der Seite. Erst aus der Seite selbst, weil Apps wie Discord
  /// nur mit `history.pushState` weiterschalten; geht das nicht (Seite lädt
  /// noch), die zuletzt gemeldete.
  Future<Uri?> currentUrl() async {
    try {
      final href = await webview.evaluateJavaScript('location.href');
      if (href is String) return Uri.tryParse(href);
    } catch (_) {
      // Seite noch nicht so weit oder Fenster zu.
    }
    final url = webview.navigationState.value.url;
    return url == null ? null : Uri.tryParse(url);
  }

  /// Die Cookies, die an die Seite gehen, die gerade offen ist, auch die
  /// HttpOnly-Cookies (die liest JavaScript nicht).
  Future<List<WebCookie>> cookies() async =>
      webCookiesFromWebview(await webview.getAllCookies());

  /// Schließt das Fenster; ist es schon zu, passiert nichts.
  Future<void> close() async {
    if (_closed) return;
    try {
      await webview.close();
    } catch (e) {
      Logs().v('Webfenster unter Linux ließ sich nicht schließen', e);
    }
  }
}

/// Die Cookies des Plugins in der Form von [WebCookies]. WebKitGTK nennt die
/// Domain, wie sie gesetzt wurde: mit Punkt (`.google.com`) für die Domain
/// und ihre Unterdomains, ohne für nur diesen Host.
List<WebCookie> webCookiesFromWebview(Iterable<WebviewCookie> cookies) => [
  for (final cookie in cookies)
    WebCookie(
      name: cookie.name,
      value: cookie.value,
      domain: cookie.domain,
      path: cookie.path,
    ),
];

/// Was ein Fenster, das nur ein lokales Dokument zeigt, mit einer Navigation
/// macht ([localDocumentNavigation]).
enum LocalDocumentNavigation {
  /// Im Fenster laden.
  allow,

  /// Nicht laden, sondern mit der App des Systems öffnen (Browser, Mail).
  openExternally,

  /// Weder laden noch öffnen.
  block,
}

/// Entscheidet für ein Fenster, das nur [documentUrl] (`file://…`) zeigt, über
/// die Navigation nach [url]: das Dokument selbst (auch mit Sprungmarke) und
/// `about:` laden, Links ins Netz und andere Apps (`mailto:`, `tel:` …) nach
/// draußen geben, alles andere sperren. Andere lokale Dateien, `data:` und
/// `javascript:` öffnet ein Link aus einer Mail so weder im Fenster noch im
/// System.
LocalDocumentNavigation localDocumentNavigation(
  String url,
  String documentUrl,
) {
  final uri = Uri.tryParse(url);
  if (uri == null) return LocalDocumentNavigation.block;
  switch (uri.scheme) {
    case 'about':
      return LocalDocumentNavigation.allow;
    case 'file':
      final document = Uri.tryParse(documentUrl);
      return document != null &&
              uri.removeFragment() == document.removeFragment()
          ? LocalDocumentNavigation.allow
          : LocalDocumentNavigation.block;
    case '' || 'data' || 'blob' || 'javascript':
      return LocalDocumentNavigation.block;
    default:
      return LocalDocumentNavigation.openExternally;
  }
}

/// Inhalt einer Seite in der App, deren Webansicht unter Linux in einem
/// eigenen Fenster läuft: ein Hinweis und, wenn [buttonLabel] gesetzt ist,
/// ein Knopf darunter.
class WebWindowHint extends StatelessWidget {
  final String text;
  final String? buttonLabel;
  final VoidCallback? onPressed;

  const WebWindowHint({
    required this.text,
    this.buttonLabel,
    this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final buttonLabel = this.buttonLabel;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.open_in_new_outlined,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
            if (buttonLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: onPressed,
                child: Text(buttonLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Grundlage der Anmeldeseiten unter Linux: Die Anmeldung läuft in einem
/// [LinuxWebWindow] ([openWindow]), die Seite in der App zeigt nur einen
/// Hinweis und „Abbrechen“. Schließt man das Fenster, ist die Anmeldung
/// abgebrochen (die Seite gibt null zurück); verlässt man die Seite, schließt
/// sie das Fenster. [finish] gibt das Ergebnis zurück.
abstract class LinuxLoginWindowState<W extends StatefulWidget, R>
    extends State<W> {
  /// Das Anmeldefenster, sobald es offen ist.
  LinuxWebWindow? window;

  bool _done = false;
  bool _failed = false;

  /// Ob [finish] schon lief.
  bool get done => _done;

  /// Titel der Seite in der App.
  String title(L10n l10n);

  /// Text, wenn sich das Fenster nicht öffnen ließ.
  String failedText(L10n l10n) => l10n.networkLoginWindowUnsupported;

  /// Öffnet das Anmeldefenster.
  Future<LinuxWebWindow> openWindow();

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final LinuxWebWindow window;
    try {
      window = await openWindow();
    } catch (e, s) {
      Logs().w('Anmeldefenster unter Linux nicht geöffnet', e, s);
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) {
      await window.close();
      return;
    }
    setState(() => this.window = window);
    await window.onClose;
    if (!_done && mounted) Navigator.of(context).pop();
  }

  /// Schließt das Fenster, wartet auf [cleanUp] und gibt [result] an den
  /// Aufrufer der Seite. Nur der erste Aufruf zählt.
  Future<void> finish(R result, {Future<void> Function()? cleanUp}) async {
    if (_done) return;
    _done = true;
    await window?.close();
    try {
      await cleanUp?.call();
    } catch (e, s) {
      Logs().w('Aufräumen nach der Anmeldung unter Linux fehlgeschlagen', e, s);
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  void dispose() {
    window?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title(l10n))),
      body: _failed
          ? WebWindowHint(text: failedText(l10n))
          : window == null
          ? const Center(child: CircularProgressIndicator.adaptive())
          : WebWindowHint(
              text: l10n.networkLoginWindowSeparate,
              buttonLabel: l10n.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
    );
  }
}
