import 'package:fluffychat/link_preview/card_formats.dart';
import 'package:fluffychat/link_preview/link_preview_model.dart';
import 'package:fluffychat/link_preview/page_metadata.dart';
import 'package:fluffychat/link_preview/url_patterns.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final page = Uri.parse('https://example.com/artikel/1');

  group('Seiten-Metadaten', () {
    test('Open Graph hat Vorrang vor Twitter und HTML', () {
      const html = '''
<html><head>
<title>HTML-Titel</title>
<meta name="description" content="HTML-Beschreibung">
<meta property="og:title" content="OG-Titel">
<meta property="og:description" content="OG   Beschreibung">
<meta property="og:image" content="/bild.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:site_name" content="Beispiel">
<meta name="twitter:title" content="Twitter-Titel">
<link rel="icon" href="data:image/x-icon;base64,AAAA">
<link rel="apple-touch-icon" href="/touch.png">
</head></html>''';
      final meta = parsePageMetadata(html, page);
      final p = previewFromPage(
        url: page.toString(),
        pageUrl: page,
        meta: meta,
      );
      expect(p.title, 'OG-Titel');
      expect(p.description, 'OG Beschreibung');
      expect(p.imageUrl, 'https://example.com/bild.jpg');
      expect(p.largeImage, isTrue);
      expect(p.siteName, 'Beispiel');
      // data:-Symbole (wie bei Forge) werden übergangen.
      expect(p.iconUrl, 'https://example.com/touch.png');
    });

    test('Twitter Card summary gibt ein kleines Bild', () {
      const html = '''
<meta name="twitter:card" content="summary">
<meta name="twitter:title" content="T">
<meta name="twitter:image" content="https://cdn.example.com/a.png">''';
      final p = previewFromPage(
        url: page.toString(),
        pageUrl: page,
        meta: parsePageMetadata(html, page),
      );
      expect(p.title, 'T');
      expect(p.imageUrl, 'https://cdn.example.com/a.png');
      expect(p.largeImage, isFalse);
    });

    test('nur <title> und description als Rückfall', () {
      const html =
          '<title> Nur   Titel </title><meta name="description" content="D">';
      final p = previewFromPage(
        url: page.toString(),
        pageUrl: page,
        meta: parsePageMetadata(html, page),
      );
      expect(p.title, 'Nur Titel');
      expect(p.description, 'D');
      expect(p.siteName, isNull);
      expect(p.host, 'example.com');
    });

    test('oEmbed-Discovery und oEmbed-Daten', () {
      const html = '''
<link rel="alternate" type="application/json+oembed" href="/oembed?url=x">
<meta property="og:title" content="OG">''';
      final meta = parsePageMetadata(html, page);
      expect(meta.oembedUrl, 'https://example.com/oembed?url=x');
      final p = previewFromPage(
        url: page.toString(),
        pageUrl: page,
        meta: meta,
        oembed: {
          'type': 'video',
          'title': 'Video-Titel',
          'author_name': 'Kanal',
          'provider_name': 'VideoSeite',
          'thumbnail_url': 'https://i.example.com/t.jpg',
        },
      );
      expect(p.title, 'Video-Titel');
      expect(p.siteName, 'VideoSeite');
      expect(p.imageUrl, 'https://i.example.com/t.jpg');
      expect(p.largeImage, isTrue);
      expect(p.fields.single.kind, LinkPreviewFieldKind.author);
      expect(p.fields.single.value, 'Kanal');
    });

    test('JSON-LD Produkt mit Preis und Bewertung', () {
      const html = '''
<script type="application/ld+json">
{"@context":"https://schema.org","@graph":[
 {"@type":"WebSite","name":"Shop"},
 {"@type":"Product","name":"Kaffeemühle","description":"Gut",
  "image":["https://shop.example.com/m.jpg"],
  "offers":{"@type":"Offer","price":"49.90","priceCurrency":"EUR"},
  "aggregateRating":{"ratingValue":"4.6","reviewCount":"120"}}
]}
</script>
<script type="application/ld+json">{kaputt</script>''';
      final p = previewFromPage(
        url: page.toString(),
        pageUrl: page,
        meta: parsePageMetadata(html, page),
      );
      expect(p.title, 'Kaffeemühle');
      expect(p.imageUrl, 'https://shop.example.com/m.jpg');
      final byKind = {for (final f in p.fields) f.kind: f.value};
      expect(byKind[LinkPreviewFieldKind.price], '49.90 EUR');
      expect(byKind[LinkPreviewFieldKind.rating], '4.6 / 5 (120)');
    });

    test('Login-Seite ohne Meta liefert nur den Titel', () {
      final meta = parsePageMetadata(
        '<title>Login</title><link rel="icon" href="data:x">',
        Uri.parse('https://forge.deltastone.com/ticket/1'),
      );
      expect(meta.title, 'Login');
      expect(meta.iconUrl, isNull);
    });
  });

  group('Karten in Events', () {
    test('com.beeper.linkpreviews mit verschlüsseltem Bild', () {
      final previews = bundledPreviews({
        'body': 'https://example.com',
        'com.beeper.linkpreviews': [
          {
            'matched_url': 'https://example.com',
            'og:title': 'Beispiel',
            'og:description': 'Text',
            'og:image:width': 1200,
            'og:image:height': 600,
            'beeper:image:encryption': {
              'url': 'mxc://server/abc',
              'key': {'k': 'K'},
              'iv': 'IV',
              'hashes': {'sha256': 'H'},
            },
          },
          {'matched_url': 'https://leer.example.com'},
        ],
      });
      expect(previews, hasLength(1));
      final p = previews.single;
      expect(p.source, LinkPreviewSource.bundled);
      expect(p.imageUrl, 'mxc://server/abc');
      expect(p.imageEncryption?['iv'], 'IV');
      expect(p.largeImage, isTrue);
    });

    test('Google Chat cardsV2 wie von Forge', () {
      final p = previewFromCardEntry({
        'url': 'https://forge.deltastone.com/ticket/862b',
        'cardsV2': [
          {
            'cardId': 'ticket',
            'card': {
              'header': {
                'title': 'SCDEKV-12 Login reparieren',
                'subtitle': 'Ticket · In Arbeit',
                'imageUrl': 'https://forge.deltastone.com/icon.png',
              },
              'sections': [
                {
                  'widgets': [
                    {
                      'decoratedText': {
                        'topLabel': 'Status',
                        'text': '<b>In Arbeit</b>',
                        'startIcon': {'knownIcon': 'BOOKMARK'},
                      },
                    },
                    {
                      'decoratedText': {
                        'topLabel': 'Zugewiesen',
                        'text': 'Denny',
                      },
                    },
                    {
                      'textParagraph': {'text': 'Beschreibung<br>Zeile 2'},
                    },
                    {
                      'buttonList': {
                        'buttons': [
                          {
                            'text': 'In Forge öffnen',
                            'onClick': {
                              'openLink': {
                                'url':
                                    'https://forge.deltastone.com/ticket/862b',
                              },
                            },
                          },
                          {
                            'text': 'Aktion',
                            'onClick': {
                              'action': {'function': 'x'},
                            },
                          },
                        ],
                      },
                    },
                  ],
                },
              ],
            },
          },
        ],
      })!;
      expect(p.source, LinkPreviewSource.googleChatCard);
      expect(p.title, 'SCDEKV-12 Login reparieren');
      expect(p.description, 'Ticket · In Arbeit\nBeschreibung Zeile 2');
      expect(p.iconUrl, 'https://forge.deltastone.com/icon.png');
      expect(p.fields.map((f) => '${f.label}=${f.value}'), [
        'Status=In Arbeit',
        'Zugewiesen=Denny',
      ]);
      // Nur Buttons, die einen Link öffnen.
      expect(p.buttons.single.label, 'In Forge öffnen');
    });

    test('Google-Chat-Karte: Symbole der Zeilen', () {
      final p = previewFromCardEntry({
        'url': 'https://forge.deltastone.com/ticket/1',
        'cardsV2': [
          {
            'cardId': 'c',
            'card': {
              'header': {'title': 'GKFA-63'},
              'sections': [
                {
                  'widgets': [
                    {
                      'decoratedText': {
                        'topLabel': 'Status',
                        'text': 'Offen',
                        'startIcon': {'knownIcon': 'BOOKMARK'},
                      },
                    },
                    {
                      'decoratedText': {
                        'topLabel': 'Umgebung',
                        'text': 'prod',
                        'startIcon': {
                          'materialIcon': {'name': 'dns'},
                        },
                      },
                    },
                    {
                      'decoratedText': {'topLabel': 'Ohne', 'text': 'x'},
                    },
                  ],
                },
              ],
            },
          },
        ],
      })!;
      expect(p.fields.map((f) => f.icon), ['BOOKMARK', 'dns', null]);
      // Das Symbol übersteht den Cache.
      final back = LinkPreview.fromJson(p.toJson())!;
      expect(back.fields.first.icon, 'BOOKMARK');
    });

    test('Adaptive Card mit FactSet und Action.OpenUrl', () {
      final p = previewFromCardEntry({
        'url': 'https://example.com/x',
        'adaptive_card': {
          'type': 'AdaptiveCard',
          'version': '1.5',
          'body': [
            {
              'type': 'ColumnSet',
              'columns': [
                {
                  'items': [
                    {
                      'type': 'Image',
                      'url': 'https://example.com/p.png',
                      'style': 'Person',
                    },
                  ],
                },
                {
                  'items': [
                    {
                      'type': 'TextBlock',
                      'text': 'Bestellung 42',
                      'weight': 'Bolder',
                    },
                  ],
                },
              ],
            },
            {'type': 'TextBlock', 'text': 'Unterwegs'},
            {
              'type': 'FactSet',
              'facts': [
                {'title': 'Lieferung', 'value': 'Morgen'},
              ],
            },
            {'type': 'Image', 'url': 'https://example.com/karte.png'},
          ],
          'actions': [
            {
              'type': 'Action.OpenUrl',
              'title': 'Verfolgen',
              'url': 'https://example.com/track',
            },
            {'type': 'Action.Submit', 'title': 'Senden'},
          ],
        },
      })!;
      expect(p.source, LinkPreviewSource.adaptiveCard);
      expect(p.title, 'Bestellung 42');
      expect(p.description, 'Unterwegs');
      expect(p.iconUrl, 'https://example.com/p.png');
      expect(p.imageUrl, 'https://example.com/karte.png');
      expect(p.fields.single.label, 'Lieferung');
      expect(p.buttons.single.url, 'https://example.com/track');
    });

    test('com.deltastone.cards im Inhalt', () {
      final cards = contentCards({
        'com.deltastone.cards': [
          {
            'url': 'https://a.example.com',
            'preview': {'og:title': 'A'},
          },
          'unsinn',
        ],
      });
      expect(cards.single.title, 'A');
    });
  });

  group('Links und Muster', () {
    test('HTML: Links außerhalb von Code und Antwort', () {
      final links = extractLinks(
        body: '',
        formattedBody:
            '<mx-reply><a href="https://zitat.example.com">z</a></mx-reply>'
            'Schau <a href="https://github.com/deltastone/ds-common/pull/818">hier</a> '
            '<code>https://code.example.com</code> '
            'und https://forge.deltastone.com/ticket/abc.',
        max: 5,
      );
      expect(links, [
        'https://github.com/deltastone/ds-common/pull/818',
        'https://forge.deltastone.com/ticket/abc',
      ]);
    });

    test('Klartext: Satzzeichen, Klammern, Doppelte, matrix.to', () {
      final links = extractLinks(
        body:
            '(siehe https://example.com/a), https://example.com/a! '
            'https://de.wikipedia.org/wiki/Test_(Begriff) '
            'https://matrix.to/#/@a:b `https://code.example.com`',
        max: 5,
      );
      expect(links, [
        'https://example.com/a',
        'https://de.wikipedia.org/wiki/Test_(Begriff)',
      ]);
    });

    test('höchstens max Links', () {
      expect(
        extractLinks(body: 'https://a.de https://b.de https://c.de'),
        hasLength(2),
      );
    });

    test('soleLink: nur ein Link ersetzt den Text', () {
      expect(
        soleLink('  https://github.com/deltastone/ds-common/pull/818 '),
        'https://github.com/deltastone/ds-common/pull/818',
      );
      expect(soleLink('<https://example.com/a>'), 'https://example.com/a');
      expect(soleLink('https://example.com/a wasn damit?'), isNull);
      expect(soleLink('https://example.com/a.'), isNull);
      expect(soleLink('https://matrix.to/#/@a:b'), isNull);
      expect(soleLink('hallo'), isNull);
    });

    test('isImageOnly nur ohne Text', () {
      expect(
        const LinkPreview(
          url: 'https://i.example.com/a.png',
          source: LinkPreviewSource.page,
          imageUrl: 'https://i.example.com/a.png',
        ).isImageOnly,
        isTrue,
      );
      expect(
        const LinkPreview(
          url: 'https://example.com',
          source: LinkPreviewSource.page,
          title: 'T',
          imageUrl: 'https://example.com/a.png',
        ).isImageOnly,
        isFalse,
      );
    });

    test('Muster: GitHub', () {
      final pr = patternPreview(
        'https://github.com/deltastone/ds-common/pull/818',
      )!;
      expect(pr.title, 'deltastone/ds-common #818');
      expect(pr.kind, LinkPreviewKind.pullRequest);
      expect(pr.siteName, 'GitHub');
      expect(
        patternPreview('https://github.com/a/b/commit/0123456789abcdef')!.title,
        'a/b@0123456',
      );
      expect(
        patternPreview('https://github.com/a/b')!.kind,
        LinkPreviewKind.repository,
      );
      expect(patternPreview('https://github.com/a/b/blob/main/x'), isNull);
    });

    test('Muster: Forge', () {
      final t = patternPreview(
        'https://forge.deltastone.com/ticket/862b7fbb-2b12-47ec-895c-f5264f2a966f',
      )!;
      expect(t.siteName, 'Forge');
      expect(t.kind, LinkPreviewKind.ticket);
      expect(t.title, '862b7fbb…');
      expect(patternPreview('https://forge.deltastone.com/'), isNull);
    });

    test('JSON hin und zurück', () {
      final p = patternPreview(
        'https://github.com/deltastone/ds-common/pull/818',
      )!;
      final back = LinkPreview.fromJson(p.toJson())!;
      expect(back.title, p.title);
      expect(back.kind, p.kind);
      expect(back.source, LinkPreviewSource.pattern);
    });
  });
}
