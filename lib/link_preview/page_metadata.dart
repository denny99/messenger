// Messenger: liest aus einer abgerufenen HTML-Seite, was eine Link-Karte
// braucht: Open Graph, Twitter/X Cards, JSON-LD (schema.org), oEmbed-Discovery,
// `<title>`, `meta description`, Favicon. Reine Funktionen, damit sie in
// einem Isolate laufen und ohne Netz getestet werden können.

import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'link_preview_model.dart';

/// Rohdaten einer Seite, noch nicht zu einer Karte zusammengeführt.
class PageMetadata {
  final Map<String, String> openGraph;
  final Map<String, String> twitter;
  final String? title;
  final String? description;
  final String? iconUrl;
  final String? oembedUrl;
  final List<Map<String, Object?>> jsonLd;

  const PageMetadata({
    this.openGraph = const {},
    this.twitter = const {},
    this.title,
    this.description,
    this.iconUrl,
    this.oembedUrl,
    this.jsonLd = const [],
  });
}

String? _clean(String? s, {int max = 500}) {
  if (s == null) return null;
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  return t.length > max ? '${t.substring(0, max - 1)}…' : t;
}

String? _resolve(Uri base, String? href) {
  if (href == null || href.trim().isEmpty) return null;
  final uri = Uri.tryParse(href.trim());
  if (uri == null) return null;
  final resolved = base.resolveUri(uri);
  if (resolved.scheme != 'http' && resolved.scheme != 'https') return null;
  return resolved.toString();
}

/// Liest die Metadaten aus [html] der Seite [pageUrl].
PageMetadata parsePageMetadata(String html, Uri pageUrl) {
  final doc = html_parser.parse(html);
  final og = <String, String>{};
  final twitter = <String, String>{};
  String? description;

  for (final meta in doc.querySelectorAll('meta')) {
    final key = (meta.attributes['property'] ?? meta.attributes['name'])
        ?.trim()
        .toLowerCase();
    final content = meta.attributes['content'];
    if (key == null || content == null || content.trim().isEmpty) continue;
    if (key.startsWith('og:')) {
      og.putIfAbsent(key.substring(3), content.trim);
    } else if (key.startsWith('twitter:')) {
      twitter.putIfAbsent(key.substring(8), content.trim);
    } else if (key == 'description') {
      description ??= content;
    }
  }

  String? oembed;
  String? icon;
  var iconScore = -1;
  for (final link in doc.querySelectorAll('link')) {
    final rel = (link.attributes['rel'] ?? '').toLowerCase().split(
      RegExp(r'\s+'),
    );
    final type = (link.attributes['type'] ?? '').toLowerCase();
    final href = link.attributes['href'];
    if (rel.contains('alternate') && type == 'application/json+oembed') {
      oembed ??= _resolve(pageUrl, href);
    }
    // Bevorzugt große Symbole, nie data:-URLs (die liefert z. B. Forge).
    final score = rel.contains('apple-touch-icon')
        ? 3
        : rel.contains('icon')
        ? (type.contains('svg') ? 1 : 2)
        : -1;
    if (score > iconScore) {
      final resolved = _resolve(pageUrl, href);
      if (resolved != null) {
        icon = resolved;
        iconScore = score;
      }
    }
  }

  final jsonLd = <Map<String, Object?>>[];
  for (final script in doc.querySelectorAll(
    'script[type="application/ld+json"]',
  )) {
    try {
      _collectJsonLd(jsonDecode(script.text), jsonLd);
    } catch (_) {
      // Kaputtes JSON-LD ist häufig; einfach übergehen.
    }
  }

  return PageMetadata(
    openGraph: og,
    twitter: twitter,
    title: _clean(doc.querySelector('title')?.text, max: 300),
    description: _clean(description),
    iconUrl: icon,
    oembedUrl: oembed,
    jsonLd: jsonLd,
  );
}

void _collectJsonLd(Object? node, List<Map<String, Object?>> out) {
  if (out.length > 20) return;
  if (node is List) {
    for (final n in node) {
      _collectJsonLd(n, out);
    }
  } else if (node is Map) {
    final map = node.cast<String, Object?>();
    if (map['@graph'] is List) {
      _collectJsonLd(map['@graph'], out);
    } else {
      out.add(map);
    }
  }
}

String? _string(Object? v) {
  if (v is String) return v;
  if (v is num) return v.toString();
  if (v is List && v.isNotEmpty) return _string(v.first);
  if (v is Map) return _string(v['name'] ?? v['url'] ?? v['@id']);
  return null;
}

Set<String> _types(Map<String, Object?> node) {
  final t = node['@type'];
  if (t is String) return {t};
  if (t is List) return t.whereType<String>().toSet();
  return const {};
}

const _jsonLdSkip = {
  'WebSite',
  'Organization',
  'BreadcrumbList',
  'SearchAction',
  'WebPage',
  'ImageObject',
};

/// Der Knoten aus JSON-LD, der die Seite am besten beschreibt.
Map<String, Object?>? _mainJsonLd(List<Map<String, Object?>> nodes) {
  for (final n in nodes) {
    final types = _types(n);
    if (types.isNotEmpty && types.every(_jsonLdSkip.contains)) continue;
    if (n['name'] != null || n['headline'] != null) return n;
  }
  return null;
}

String? _isoDate(String? s) {
  if (s == null) return null;
  final d = DateTime.tryParse(s);
  if (d == null) return _clean(s, max: 40);
  final local = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final date = '${local.year}-${two(local.month)}-${two(local.day)}';
  return s.contains('T')
      ? '$date ${two(local.hour)}:${two(local.minute)}'
      : date;
}

List<LinkPreviewField> _jsonLdFields(Map<String, Object?> node) {
  final fields = <LinkPreviewField>[];
  void add(LinkPreviewFieldKind kind, String? value) {
    final v = _clean(value, max: 120);
    if (v != null) fields.add(LinkPreviewField(kind: kind, value: v));
  }

  final types = _types(node);
  final offers = node['offers'];
  final offer = offers is List && offers.isNotEmpty ? offers.first : offers;
  if (offer is Map) {
    final price = _string(offer['price'] ?? offer['lowPrice']);
    final currency = _string(offer['priceCurrency']);
    if (price != null) {
      add(LinkPreviewFieldKind.price, [price, ?currency].join(' '));
    }
  }
  final rating = node['aggregateRating'];
  if (rating is Map) {
    final value = _string(rating['ratingValue']);
    final best = _string(rating['bestRating']) ?? '5';
    final count = _string(rating['ratingCount'] ?? rating['reviewCount']);
    if (value != null) {
      add(
        LinkPreviewFieldKind.rating,
        '$value / $best${count == null ? '' : ' ($count)'}',
      );
    }
  }
  if (types.any((t) => t.endsWith('Event'))) {
    add(LinkPreviewFieldKind.startDate, _isoDate(_string(node['startDate'])));
    add(LinkPreviewFieldKind.location, _string(node['location']));
  } else {
    add(LinkPreviewFieldKind.author, _string(node['author']));
    add(
      LinkPreviewFieldKind.published,
      _isoDate(_string(node['datePublished'])),
    );
  }
  return fields;
}

bool _isLargeImage({
  String? twitterCard,
  String? width,
  String? height,
  String? ogType,
}) {
  if (twitterCard == 'summary_large_image' || twitterCard == 'player') {
    return true;
  }
  if (twitterCard == 'summary') return false;
  final w = int.tryParse(width ?? '');
  final h = int.tryParse(height ?? '');
  if (w != null && h != null && h > 0) return w / h >= 1.3 && w >= 400;
  return ogType == 'video.other' || ogType == 'video';
}

/// Führt Seite und oEmbed zu einer Karte zusammen. Vorrang je Feld:
/// oEmbed, Open Graph, Twitter, JSON-LD, HTML.
LinkPreview previewFromPage({
  required String url,
  required Uri pageUrl,
  required PageMetadata meta,
  Map<String, Object?>? oembed,
}) {
  final og = meta.openGraph;
  final tw = meta.twitter;
  final ld = _mainJsonLd(meta.jsonLd);

  String? first(List<String?> values, {int max = 500}) {
    for (final v in values) {
      final c = _clean(v, max: max);
      if (c != null) return c;
    }
    return null;
  }

  final title = first([
    _string(oembed?['title']),
    og['title'],
    tw['title'],
    _string(ld?['headline'] ?? ld?['name']),
    meta.title,
  ], max: 300);
  final description = first([
    og['description'],
    tw['description'],
    _string(ld?['description']),
    meta.description,
  ]);
  final image = first([
    _resolve(pageUrl, _string(oembed?['thumbnail_url'])),
    _resolve(pageUrl, og['image:secure_url'] ?? og['image'] ?? og['image:url']),
    _resolve(pageUrl, tw['image'] ?? tw['image:src']),
    _resolve(pageUrl, _string(ld?['image'] ?? ld?['thumbnailUrl'])),
  ], max: 2000);
  final siteName = first([
    _string(oembed?['provider_name']),
    og['site_name'],
    tw['site'],
  ], max: 80);

  final fields = <LinkPreviewField>[];
  final oembedAuthor = _clean(_string(oembed?['author_name']), max: 120);
  if (oembedAuthor != null) {
    fields.add(
      LinkPreviewField(kind: LinkPreviewFieldKind.author, value: oembedAuthor),
    );
  }
  if (ld != null) {
    for (final f in _jsonLdFields(ld)) {
      if (f.kind == LinkPreviewFieldKind.author && oembedAuthor != null) {
        continue;
      }
      fields.add(f);
    }
  }

  final oembedType = _string(oembed?['type']);
  return LinkPreview(
    url: url,
    source: LinkPreviewSource.page,
    siteName: siteName,
    title: title,
    description: description,
    imageUrl: image,
    largeImage:
        oembedType == 'video' ||
        oembedType == 'photo' ||
        _isLargeImage(
          twitterCard: tw['card'],
          width:
              og['image:width'] ??
              _string(oembed?['thumbnail_width']) ??
              tw['image:width'],
          height:
              og['image:height'] ??
              _string(oembed?['thumbnail_height']) ??
              tw['image:height'],
          ogType: og['type'],
        ),
    iconUrl: meta.iconUrl,
    fields: fields.take(4).toList(),
  );
}

/// Karte für eine URL, die direkt ein Bild liefert.
LinkPreview previewForImage(String url) => LinkPreview(
  url: url,
  source: LinkPreviewSource.page,
  imageUrl: url,
  largeImage: true,
);

/// Entfernt Tags aus Kartentexten (Google Chat erlaubt `<b>`, `<font>` …).
String? stripMarkup(String? text) {
  if (text == null) return null;
  if (!text.contains('<') && !text.contains('&')) return _clean(text);
  final fragment = html_parser.parseFragment(
    text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
  );
  return _clean(_textOf(fragment));
}

String _textOf(dom.Node node) =>
    node.nodes.map((n) => n is dom.Text ? n.text : _textOf(n)).join();
