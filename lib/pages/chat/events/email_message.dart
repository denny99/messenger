import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Messenger: Mails aus der Mail-Bridge (matrimail) bringen ihr HTML im
/// formatted_body mit, Newsletter und große Mails als Datei
/// `original-email.html(.gz)`. Der HTML-Renderer des Chats kann Mail-Layouts
/// (Tabellen, Inline-Styles) nicht darstellen. Deshalb im Chat eine Karte mit
/// dem Text als Vorschau und „E-Mail ansehen“, das die Mail in einer
/// eingebetteten Webansicht zeigt: ohne JavaScript, Bilder aus dem Netz erst
/// auf Wunsch (Zählpixel), Links im Browser.

const _htmlFileNames = {'original-email.html', 'original-email.html.gz'};

/// Ob [event] eine Mail mit eigenem HTML-Layout ist (nicht eine kurze Antwort,
/// die man selbst im Chat geschrieben hat).
bool isEmailHtmlMessage(Event event) {
  if (!event.isRichMessage || !isEmailRoom(event.room)) return false;
  final html = event.formattedText;
  return html.length > 1500 ||
      html.contains('<table') ||
      html.contains('<style');
}

/// Ob [event] die als Datei angehängte Original-Mail ist.
bool isEmailHtmlFile(Event event) =>
    isEmailRoom(event.room) &&
    _htmlFileNames.contains(
      event.content.tryGet<String>('filename') ?? event.body,
    );

/// Die Hinweiszeilen der Bridge, die in der Vorschau nur stören.
final _bridgeNotice = RegExp(
  r'\[(Marketing-style HTML kept as attachment|Full HTML too large to send '
  r'inline|Email content is HTML-only)[^\]]*\]',
);

class EmailMessageCard extends StatelessWidget {
  final Event event;
  final Color textColor;

  const EmailMessageCard({
    required this.event,
    required this.textColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final preview = event.body
        .replaceAll(_bridgeNotice, '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    final isFile = event.messageType == MessageTypes.File;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isFile && preview.isNotEmpty)
            Text(
              preview,
              maxLines: 8,
              overflow: TextOverflow.fade,
              style: TextStyle(color: textColor, height: 1.35),
            ),
          if (isFile)
            Text(
              'Die Mail mit ihrem Layout',
              style: TextStyle(color: textColor.withValues(alpha: 0.8)),
            ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.mail_outline, size: 18),
            label: const Text('E-Mail ansehen'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EmailViewPage(event: event),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmailViewPage extends StatefulWidget {
  final Event event;

  const EmailViewPage({required this.event, super.key});

  @override
  State<EmailViewPage> createState() => _EmailViewPageState();
}

class _EmailViewPageState extends State<EmailViewPage> {
  late final WebViewController _controller;
  String? _html;
  Object? _error;
  bool _remoteImages = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null ||
                uri.scheme == 'about' ||
                uri.scheme == 'data' ||
                uri.scheme == 'file') {
              return NavigationDecision.navigate;
            }
            launchUrl(uri, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          },
        ),
      );
    _load();
  }

  Future<void> _load() async {
    try {
      final html = await _emailHtml(widget.event);
      if (!mounted) return;
      setState(() => _html = html);
      await _show();
    } catch (e, s) {
      Logs().w('Mail nicht darstellbar', e, s);
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _show() =>
      _controller.loadHtmlString(emailDocument(_html!, _remoteImages));

  Future<void> _openInBrowser() async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/messenger-mail-${widget.event.eventId}.html'.replaceAll(
        RegExp(r'[^\w/.\-]'),
        '_',
      ),
    );
    await file.writeAsString(emailDocument(_html!, true));
    await launchUrl(Uri.file(file.path));
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.event.room;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          room.getDisplayNameWithoutBots(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_html != null)
            TextButton.icon(
              icon: Icon(
                _remoteImages
                    ? Icons.hide_image_outlined
                    : Icons.image_outlined,
              ),
              label: Text(_remoteImages ? 'Bilder aus' : 'Bilder laden'),
              onPressed: () {
                setState(() => _remoteImages = !_remoteImages);
                _show();
              },
            ),
          if (_html != null && PlatformInfos.isMacOS)
            IconButton(
              tooltip: 'Im Browser öffnen',
              icon: const Icon(Icons.open_in_new_outlined),
              onPressed: _openInBrowser,
            ),
        ],
      ),
      body: _error != null
          ? const Center(child: Text('Die Mail ließ sich nicht laden.'))
          : _html == null
          ? const Center(child: CircularProgressIndicator.adaptive())
          : WebViewWidget(controller: _controller),
    );
  }
}

/// Das HTML der Mail: aus dem Anhang oder aus dem formatted_body.
Future<String> _emailHtml(Event event) async {
  if (event.messageType != MessageTypes.File) return event.formattedText;
  final file = await event.downloadAndDecryptAttachment();
  var bytes = file.bytes;
  if (file.name.endsWith('.gz') ||
      (bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b)) {
    bytes = GZipDecoder().decodeBytes(bytes);
  }
  return utf8.decode(bytes, allowMalformed: true);
}

/// Hüllt die Mail in ein Dokument mit Content-Security-Policy: kein Skript,
/// Bilder aus dem Netz nur mit [remoteImages]. Das meta-Tag vor dem HTML der
/// Mail landet beim Parsen im head, auch wenn die Mail ein eigenes `<html>` hat.
@visibleForTesting
String emailDocument(String html, bool remoteImages) {
  final img = remoteImages ? 'img-src data: https: http:' : 'img-src data:';
  const base =
      "default-src 'none'; style-src 'unsafe-inline' https:; "
      'font-src data: https:';
  final csp = '$base; $img';
  return '<meta charset="utf-8">'
      '<meta http-equiv="Content-Security-Policy" content="$csp">'
      '<meta name="viewport" content="width=device-width, initial-scale=1">'
      '<style>body{margin:0;padding:12px;background:#fff;color:#111;'
      'font-family:-apple-system,Helvetica,Arial,sans-serif}'
      'img{max-width:100%}</style>'
      '$html';
}
