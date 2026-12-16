import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:matrix/matrix.dart';

// Messenger: Textfassung einer Nachricht ohne die Teile eines HTML-Dokuments,
// die kein Inhalt sind.
//
// Die Mail-Bridge schickt Mails mit vollem HTML im `formatted_body`: `<head>`,
// `<style>`, Kommentare, bei Outlook-Mails auch `<!--[if mso]>…<![endif]-->`.
// Die Ansicht „E-Mail ansehen“ braucht das so. Die Textfassung des SDK
// (`plaintextBody: true`) nimmt aber den Text aller Knoten, auch den von
// `<style>`; dann stünde in der Chatliste `#outlook a { padding: 0; } …`.
// Die Funktionen hier räumen das HTML vorher auf, nur wenn es solche Teile
// hat; sonst geht das Event unverändert an das SDK.

/// Schneller Vortest: ob [html] Teile hat, die [stripHtmlDocumentParts]
/// entfernt.
final _documentParts = RegExp(
  r'<(?:head|style|script|title)\b|<!--',
  caseSensitive: false,
);

/// Elemente, deren Text kein Inhalt ist.
const _nonContentSelector = 'head, style, script, title';

/// Ob [html] Teile hat, die nicht in eine Textfassung gehören.
bool hasHtmlDocumentParts(String html) => _documentParts.hasMatch(html);

/// Entfernt aus [root] `<head>`, `<style>`, `<script>`, `<title>` und alle
/// Kommentare (auch bedingte wie `<!--[if mso]>…<![endif]-->`).
void removeHtmlDocumentParts(dom.Node root) {
  final elements = switch (root) {
    final dom.Document doc => doc.querySelectorAll(_nonContentSelector),
    final dom.Element el => el.querySelectorAll(_nonContentSelector),
    final dom.DocumentFragment frag => frag.querySelectorAll(
      _nonContentSelector,
    ),
    _ => const <dom.Element>[],
  };
  for (final el in elements) {
    el.remove();
  }
  _removeComments(root);
}

void _removeComments(dom.Node node) {
  for (final child in node.nodes.toList()) {
    if (child is dom.Comment) {
      child.remove();
    } else {
      _removeComments(child);
    }
  }
}

/// [html] ohne `<head>`, `<style>`, `<script>`, `<title>` und Kommentare, als
/// Inhalt des `<body>`. Ohne solche Teile kommt [html] unverändert zurück.
String stripHtmlDocumentParts(String html) {
  if (!hasHtmlDocumentParts(html)) return html;
  final doc = html_parser.parse(html);
  removeHtmlDocumentParts(doc);
  return doc.body?.innerHtml.trim() ?? '';
}

extension PlainTextBody on Event {
  /// Wie `calcLocalizedBody(i18n, plaintextBody: true, …)`, aber ohne Style,
  /// Head und Kommentare aus Mail-HTML. Aufgeräumter Text kommt ohne
  /// Leerzeilen am Anfang und Ende (sonst bliebe die erste Zeile einer
  /// Vorschau leer).
  String calcLocalizedPlainText(
    MatrixLocalizations i18n, {
    bool hideReply = false,
    bool hideEdit = false,
    bool removeMarkdown = false,
  }) {
    final clean = withoutHtmlDocumentParts;
    final text = clean.calcLocalizedBody(
      i18n,
      hideReply: hideReply,
      hideEdit: hideEdit,
      plaintextBody: true,
      removeMarkdown: removeMarkdown,
    );
    return identical(clean, this) ? text : text.trim();
  }

  /// Wie `calcUnlocalizedBody(plaintextBody: true, …)`, aber ohne Style,
  /// Head und Kommentare aus Mail-HTML.
  String calcUnlocalizedPlainText({
    bool hideReply = false,
    bool hideEdit = false,
    bool removeMarkdown = false,
  }) {
    final clean = withoutHtmlDocumentParts;
    final text = clean.calcUnlocalizedBody(
      hideReply: hideReply,
      hideEdit: hideEdit,
      plaintextBody: true,
      removeMarkdown: removeMarkdown,
    );
    return identical(clean, this) ? text : text.trim();
  }

  /// Dieses Event, oder eine Kopie mit aufgeräumtem `formatted_body` (auch
  /// in `m.new_content`), wenn das HTML Head, Style, Script, Title oder
  /// Kommentare enthält.
  Event get withoutHtmlDocumentParts {
    final formatted = content.tryGet<String>('formatted_body', TryGet.silent);
    final newContent = content.tryGetMap<String, Object?>(
      'm.new_content',
      TryGet.silent,
    );
    final newFormatted = newContent?.tryGet<String>(
      'formatted_body',
      TryGet.silent,
    );
    final cleanMain = formatted != null && hasHtmlDocumentParts(formatted);
    final cleanNew = newFormatted != null && hasHtmlDocumentParts(newFormatted);
    if (!cleanMain && !cleanNew) return this;

    final copy = Map<String, dynamic>.of(content);
    if (cleanMain) copy['formatted_body'] = stripHtmlDocumentParts(formatted);
    if (cleanNew) {
      copy['m.new_content'] = Map<String, Object?>.of(newContent!)
        ..['formatted_body'] = stripHtmlDocumentParts(newFormatted);
    }
    return Event(
      // Ein Event im Versand würde der Konstruktor womöglich als
      // fehlgeschlagen melden; für den Text zählt der Status nicht.
      status: status.isSending ? EventStatus.sent : status,
      content: copy,
      type: type,
      eventId: EventId(eventId),
      senderId: senderId,
      originServerTs: originServerTs,
      unsigned: unsigned,
      stateKey: stateKey,
      redacts: redacts,
      room: room,
    );
  }
}
