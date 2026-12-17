// Messenger: Karten, die schon in Matrix-Events stehen, und die Antwort des
// Homeservers. Nichts hiervon ruft das Netz.
//
// Formate in Event-Inhalten:
// - `com.beeper.linkpreviews` (mautrix-Bridges) und `m.url_previews`
//   (MSC4095): Liste von Open-Graph-Objekten mit `matched_url`.
// - `com.deltastone.cards`: Liste von `{url, cardsV2 | adaptive_card}` für
//   Bots und Bridges, die fertige Karten schicken.
// - Bezugs-Event `com.deltastone.link_preview` (rel_type `m.reference` auf
//   die Nachricht), Inhalt wie ein Eintrag aus `com.deltastone.cards`. Das
//   schickt ein Vorschau-Dienst neben den Bridges.

import 'link_preview_model.dart';
import 'page_metadata.dart';

const bundledPreviewKeys = ['com.beeper.linkpreviews', 'm.url_previews'];
const cardsContentKey = 'com.deltastone.cards';
const linkPreviewEventType = 'com.deltastone.link_preview';

String? _s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

int? _i(Object? v) => v is int ? v : (v is String ? int.tryParse(v) : null);

/// Ein Open-Graph-Objekt aus `com.beeper.linkpreviews`/`m.url_previews`
/// oder aus `/preview_url`.
LinkPreview? previewFromOpenGraphJson(
  Map<String, Object?> json, {
  required String url,
  required LinkPreviewSource source,
}) {
  final w = _i(json['og:image:width']);
  final h = _i(json['og:image:height']);
  final enc =
      json['beeper:image:encryption'] ?? json['matrix:image:encryption'];
  final preview = LinkPreview(
    url: url,
    source: source,
    siteName: _s(json['og:site_name']),
    title: stripMarkup(_s(json['og:title'])),
    description: stripMarkup(_s(json['og:description'])),
    imageUrl: _s(json['og:image']) ?? _s(enc is Map ? enc['url'] : null),
    largeImage: w != null && h != null && h > 0 && w / h >= 1.3 && w >= 400,
    imageEncryption: enc is Map ? enc.cast<String, Object?>() : null,
  );
  return preview.hasContent ? preview : null;
}

/// Alle Vorschauen, die eine Bridge in den Inhalt gelegt hat.
List<LinkPreview> bundledPreviews(Map<String, Object?> content) {
  final out = <LinkPreview>[];
  for (final key in bundledPreviewKeys) {
    final list = content[key];
    if (list is! List) continue;
    for (final item in list) {
      if (item is! Map) continue;
      final json = item.cast<String, Object?>();
      final url = _s(json['matched_url']) ?? _s(json['og:url']);
      if (url == null) continue;
      final p = previewFromOpenGraphJson(
        json,
        url: url,
        source: LinkPreviewSource.bundled,
      );
      if (p != null) out.add(p);
    }
  }
  return out;
}

/// Ein Eintrag aus `com.deltastone.cards` oder der Inhalt eines
/// `com.deltastone.link_preview`-Events.
LinkPreview? previewFromCardEntry(Map<String, Object?> entry) {
  final url = _s(entry['url']);
  if (url == null) return null;
  final cards = entry['cardsV2'] ?? entry['cards_v2'];
  if (cards != null) return previewFromGoogleChatCards(cards, url: url);
  final adaptive = entry['adaptive_card'];
  if (adaptive is Map) {
    return previewFromAdaptiveCard(adaptive.cast<String, Object?>(), url: url);
  }
  final og = entry['preview'];
  if (og is Map) {
    return previewFromOpenGraphJson(
      og.cast<String, Object?>(),
      url: url,
      source: LinkPreviewSource.bundled,
    );
  }
  return null;
}

/// Alle Karten aus `com.deltastone.cards` im Inhalt.
List<LinkPreview> contentCards(Map<String, Object?> content) {
  final list = content[cardsContentKey];
  if (list is! List) return const [];
  return [
    for (final e in list)
      if (e is Map) ?previewFromCardEntry(e.cast<String, Object?>()),
  ];
}

// ---------------------------------------------------------------------------
// Google Chat Cards v2
// https://developers.google.com/workspace/chat/api/reference/rest/v1/cards

/// `startIcon` eines `decoratedText`: `materialIcon.name`, `knownIcon` oder
/// `iconUrl`.
String? _icon(Object? icon) {
  if (icon is! Map) return null;
  final material = icon['materialIcon'];
  if (material is Map) return _s(material['name']);
  return _s(icon['knownIcon']) ?? _s(icon['iconUrl']);
}

String? _openLink(Object? onClick) {
  if (onClick is! Map) return null;
  final open = onClick['openLink'];
  if (open is Map) return _s(open['url']);
  return null;
}

/// `cardsV2` als Liste (`[{cardId, card}]`), einzelnes `{card}` oder `card`.
LinkPreview? previewFromGoogleChatCards(Object? cards, {required String url}) {
  Map<String, Object?>? card;
  if (cards is List && cards.isNotEmpty && cards.first is Map) {
    final first = (cards.first as Map).cast<String, Object?>();
    card = (first['card'] is Map ? first['card'] as Map : first)
        .cast<String, Object?>();
  } else if (cards is Map) {
    final m = cards.cast<String, Object?>();
    card = (m['card'] is Map ? m['card'] as Map : m).cast<String, Object?>();
  }
  if (card == null) return null;

  final header = card['header'] is Map
      ? (card['header'] as Map).cast<String, Object?>()
      : const <String, Object?>{};
  final paragraphs = <String>[];
  final fields = <LinkPreviewField>[];
  final buttons = <LinkPreviewButton>[];
  String? image;

  void addButtons(Object? list) {
    if (list is! List) return;
    for (final b in list) {
      if (b is! Map) continue;
      final label = stripMarkup(_s(b['text']));
      final target = _openLink(b['onClick']);
      if (label != null && target != null) {
        buttons.add(LinkPreviewButton(label: label, url: target));
      }
    }
  }

  void visit(Object? widgets) {
    if (widgets is! List) return;
    for (final w in widgets) {
      if (w is! Map) continue;
      final decorated = w['decoratedText'];
      if (decorated is Map) {
        final text = stripMarkup(_s(decorated['text']));
        final label = stripMarkup(_s(decorated['topLabel']));
        final bottom = stripMarkup(_s(decorated['bottomLabel']));
        final value = [?text, ?bottom].join(' · ');
        final icon = _icon(decorated['startIcon'] ?? decorated['icon']);
        if (value.isNotEmpty) {
          if (label != null || icon != null) {
            fields.add(
              LinkPreviewField(label: label, value: value, icon: icon),
            );
          } else {
            paragraphs.add(value);
          }
        }
        final button = decorated['button'];
        if (button is Map) addButtons([button]);
      }
      final paragraph = w['textParagraph'];
      if (paragraph is Map) {
        final t = stripMarkup(_s(paragraph['text']));
        if (t != null) paragraphs.add(t);
      }
      final img = w['image'];
      if (img is Map) image ??= _s(img['imageUrl']);
      final buttonList = w['buttonList'];
      if (buttonList is Map) addButtons(buttonList['buttons']);
      final columns = w['columns'];
      if (columns is Map && columns['columnItems'] is List) {
        for (final c in columns['columnItems'] as List) {
          if (c is Map) visit(c['widgets']);
        }
      }
    }
  }

  final sections = card['sections'];
  if (sections is List) {
    for (final s in sections) {
      if (s is Map) visit(s['widgets']);
    }
  }
  final fixedFooter = card['fixedFooter'];
  if (fixedFooter is Map) {
    for (final key in ['primaryButton', 'secondaryButton']) {
      final b = fixedFooter[key];
      if (b is Map) addButtons([b]);
    }
  }

  final title = stripMarkup(_s(header['title']));
  final subtitle = stripMarkup(_s(header['subtitle']));
  final preview = LinkPreview(
    url: url,
    source: LinkPreviewSource.googleChatCard,
    title: title ?? (paragraphs.isNotEmpty ? paragraphs.removeAt(0) : null),
    description: [?subtitle, ...paragraphs].take(3).join('\n').ifEmpty,
    imageUrl: image,
    largeImage: image != null,
    iconUrl: _s(header['imageUrl']),
    fields: fields.take(8).toList(),
    buttons: buttons.take(4).toList(),
  );
  return preview.hasContent ? preview : null;
}

// ---------------------------------------------------------------------------
// Adaptive Cards (Teams, Outlook)
// https://adaptivecards.io/explorer/

LinkPreview? previewFromAdaptiveCard(
  Map<String, Object?> card, {
  required String url,
}) {
  String? title;
  final texts = <String>[];
  final fields = <LinkPreviewField>[];
  final buttons = <LinkPreviewButton>[];
  String? image;
  String? icon;

  void addAction(Object? a) {
    if (a is! Map) return;
    final type = a['type'];
    if (type == 'Action.OpenUrl') {
      final label = _s(a['title']);
      final target = _s(a['url']);
      if (label != null && target != null) {
        buttons.add(LinkPreviewButton(label: label, url: target));
      }
    }
  }

  void visit(Object? items) {
    if (items is! List) return;
    for (final item in items) {
      if (item is! Map) continue;
      switch (item['type']) {
        case 'TextBlock':
          final text = _s(item['text']);
          if (text == null) break;
          final isHeading =
              item['style'] == 'heading' ||
              item['weight'] == 'Bolder' ||
              item['size'] == 'Large' ||
              item['size'] == 'ExtraLarge';
          if (title == null && (isHeading || texts.isEmpty)) {
            title = text;
          } else {
            texts.add(text);
          }
        case 'RichTextBlock':
          final inlines = item['inlines'];
          if (inlines is List) {
            final t = inlines
                .map((i) => i is String ? i : (i is Map ? _s(i['text']) : null))
                .whereType<String>()
                .join();
            if (t.trim().isNotEmpty) texts.add(t.trim());
          }
        case 'FactSet':
          final facts = item['facts'];
          if (facts is List) {
            for (final f in facts) {
              if (f is! Map) continue;
              final label = _s(f['title']);
              final value = _s(f['value']);
              if (value != null) {
                fields.add(LinkPreviewField(label: label, value: value));
              }
            }
          }
        case 'Image':
          final src = _s(item['url']);
          if (src == null) break;
          // Kleine Bilder (Personen, Symbole) als Symbol, sonst als Bild.
          final small =
              item['size'] == 'Small' ||
              item['size'] == 'Medium' ||
              item['style'] == 'Person';
          if (small) {
            icon ??= src;
          } else {
            image ??= src;
          }
        case 'ImageSet':
          final images = item['images'];
          if (images is List && images.isNotEmpty && images.first is Map) {
            image ??= _s((images.first as Map)['url']);
          }
        case 'ColumnSet':
          final columns = item['columns'];
          if (columns is List) {
            for (final c in columns) {
              if (c is Map) visit(c['items']);
            }
          }
        case 'Container':
          visit(item['items']);
        case 'ActionSet':
          final actions = item['actions'];
          if (actions is List) actions.forEach(addAction);
      }
      final select = item['selectAction'];
      if (select != null) addAction(select);
    }
  }

  visit(card['body']);
  final actions = card['actions'];
  if (actions is List) actions.forEach(addAction);

  final preview = LinkPreview(
    url: url,
    source: LinkPreviewSource.adaptiveCard,
    title: title,
    description: texts.take(3).join('\n').ifEmpty,
    imageUrl: image,
    largeImage: image != null,
    iconUrl: icon,
    fields: fields.take(8).toList(),
    buttons: buttons.take(4).toList(),
  );
  return preview.hasContent ? preview : null;
}

extension on String {
  String? get ifEmpty => trim().isEmpty ? null : this;
}
