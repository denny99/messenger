// Messenger: Links aus Nachrichten holen und schlichte Karten aus der Form
// bekannter URLs bauen (ohne Netz). Die Muster-Karte ist der letzte Rückfall,
// etwa für private GitHub-Repos und Forge, die ohne Anmeldung nichts liefern.

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'link_preview_model.dart';

final _urlInText = RegExp(r'''https?://[^\s<>"'`]+''', caseSensitive: false);

// Satzzeichen am Ende gehören fast nie zur URL.
String _trimTrailing(String url) {
  var u = url;
  while (u.isNotEmpty && '.,;:!?»”’\''.contains(u[u.length - 1])) {
    u = u.substring(0, u.length - 1);
  }
  // Schließende Klammer nur abschneiden, wenn keine öffnende in der URL ist.
  if (u.endsWith(')') && !u.contains('(')) u = u.substring(0, u.length - 1);
  return u;
}

bool isPreviewableUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  // Matrix-Links öffnet die App selbst.
  if (uri.host == 'matrix.to') return false;
  return true;
}

/// Links aus einer Nachricht, in Reihenfolge, ohne Doppelte. Bei HTML nur
/// echte Links außerhalb von Code und Antwort-Zitat.
List<String> extractLinks({
  required String body,
  String? formattedBody,
  int max = 2,
}) {
  final found = <String>[];
  void add(String raw) {
    final url = _trimTrailing(raw.trim());
    if (found.length < max && isPreviewableUrl(url) && !found.contains(url)) {
      found.add(url);
    }
  }

  if (formattedBody != null && formattedBody.isNotEmpty) {
    final fragment = html_parser.parseFragment(formattedBody);
    void visit(dom.Node node) {
      if (node is dom.Element) {
        final tag = node.localName;
        if (tag == 'mx-reply' || tag == 'code' || tag == 'pre') return;
        if (tag == 'a') {
          final href = node.attributes['href'];
          if (href != null) add(href);
          return;
        }
      } else if (node is dom.Text) {
        for (final m in _urlInText.allMatches(node.text)) {
          add(m.group(0)!);
        }
      }
      node.nodes.forEach(visit);
    }

    fragment.nodes.forEach(visit);
    return found;
  }

  // Klartext: Code-Blöcke und `Inline-Code` übergehen, Zitate von Antworten
  // (Zeilen mit „> “) ebenso.
  final text = body
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
      .replaceAll(RegExp(r'`[^`\n]*`'), ' ')
      .split('\n')
      .where((l) => !l.startsWith('> '))
      .join('\n');
  for (final m in _urlInText.allMatches(text)) {
    add(m.group(0)!);
  }
  return found;
}

/// Die URL, wenn die Nachricht nur aus genau einem Link besteht (ohne
/// Antwort-Zitat); dann darf die Karte den Link ersetzen, wie bei iMessage.
String? soleLink(String body) {
  final text = body.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  final url = text.startsWith('<') && text.endsWith('>')
      ? text.substring(1, text.length - 1)
      : text;
  if (!isPreviewableUrl(url) || _trimTrailing(url) != url) return null;
  final m = _urlInText.matchAsPrefix(url);
  return m != null && m.end == url.length ? url : null;
}

/// Links, für die der Vorschau-Dienst auf dem Server Karten baut: Forge und
/// GitHub (Pull Requests, Issues, Commits, auch aus privaten Repos). Für
/// alles andere fragt die App ihn gar nicht erst.
bool isPreviewServiceUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  if (host == 'forge.deltastone.com') {
    return uri.pathSegments.any((s) => s.isNotEmpty);
  }
  if (host == 'github.com') {
    final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    return seg.length >= 4 &&
        const {'pull', 'issues', 'commit'}.contains(seg[2]);
  }
  return false;
}

/// Schlichte Karte aus der Form der URL, oder `null`.
LinkPreview? patternPreview(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();

  if (host == 'github.com' && seg.length >= 2) {
    final repo = '${seg[0]}/${seg[1]}';
    LinkPreview card(LinkPreviewKind kind, String title) => LinkPreview(
      url: url,
      source: LinkPreviewSource.pattern,
      siteName: 'GitHub',
      title: title,
      kind: kind,
      iconUrl: 'https://github.com/favicon.ico',
    );
    if (seg.length >= 4) {
      final n = seg[3];
      switch (seg[2]) {
        case 'pull':
          return card(LinkPreviewKind.pullRequest, '$repo #$n');
        case 'issues':
          return card(LinkPreviewKind.issue, '$repo #$n');
        case 'commit':
          return card(
            LinkPreviewKind.commit,
            '$repo@${n.length > 7 ? n.substring(0, 7) : n}',
          );
        case 'releases':
          if (seg.length >= 5 && seg[3] == 'tag') {
            return card(LinkPreviewKind.release, '$repo ${seg[4]}');
          }
      }
    }
    if (seg.length == 2) return card(LinkPreviewKind.repository, repo);
    return null;
  }

  if (host == 'forge.deltastone.com' || host.startsWith('forge.deltastone.')) {
    final kind = switch (seg.firstOrNull) {
      'ticket' || 'tickets' => LinkPreviewKind.ticket,
      'wiki' => LinkPreviewKind.wiki,
      'release' || 'releases' => LinkPreviewKind.release,
      _ => null,
    };
    if (kind == null) return null;
    final id = seg.length > 1 ? seg[1] : null;
    return LinkPreview(
      url: url,
      source: LinkPreviewSource.pattern,
      siteName: 'Forge',
      title: id == null
          ? null
          : (id.length > 13 ? '${id.substring(0, 8)}…' : id),
      kind: kind,
    );
  }
  return null;
}
