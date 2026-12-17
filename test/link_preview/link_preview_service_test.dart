import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/link_preview/link_preview_card.dart';
import 'package:fluffychat/link_preview/link_preview_model.dart';
import 'package:fluffychat/link_preview/link_preview_service.dart';
import 'package:fluffychat/link_preview/url_patterns.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('LinkPreviewService', () {
    late List<Uri> requests;
    var now = DateTime(2026, 12, 17, 10);

    LinkPreviewService service(Map<String, http.Response> pages) {
      requests = [];
      return LinkPreviewService(
        persist: false,
        now: () => now,
        httpClient: MockClient((request) async {
          requests.add(request.url);
          expect(request.headers['User-Agent'], contains('Omnigram'));
          return pages[request.url.toString()] ?? http.Response('', 404);
        }),
      );
    }

    http.Response html(String body) => http.Response(
      body,
      200,
      headers: {'content-type': 'text/html; charset=utf-8'},
    );

    test('Seite mit oEmbed, Ergebnis kommt aus dem Cache', () async {
      final s = service({
        'https://video.example.com/v/1': html(
          '<link rel="alternate" type="application/json+oembed" '
          'href="https://video.example.com/oembed?id=1">'
          '<meta property="og:title" content="OG">',
        ),
        'https://video.example.com/oembed?id=1': http.Response(
          '{"type":"video","title":"Clip","provider_name":"Video"}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      });
      final results = await Future.wait([
        s.fetch('https://video.example.com/v/1'),
        s.fetch('https://video.example.com/v/1'),
      ]);
      expect(results[0]?.title, 'Clip');
      expect(results[0]?.siteName, 'Video');
      expect(identical(results[0], results[1]), isTrue);
      expect(requests, hasLength(2));

      await s.fetch('https://video.example.com/v/1');
      expect(requests, hasLength(2));
      expect(s.cached('https://video.example.com/v/1')?.title, 'Clip');
    });

    test('Vorschau-Dienst: Karte mit dem Matrix-Token der App', () async {
      final homeserver = Uri.parse('https://family-price.de');
      final sent = <http.Request>[];
      final s = LinkPreviewService(
        persist: false,
        now: () => now,
        httpClient: MockClient((request) async {
          sent.add(request);
          final body = jsonDecode(request.body) as Map;
          if (body['url'] == 'https://forge.deltastone.com/settings') {
            return http.Response('{}', 200);
          }
          return http.Response(
            jsonEncode({
              'url': body['url'],
              'cardsV2': [
                {
                  'cardId': 'forge-link-preview',
                  'card': {
                    'header': {
                      'title': 'OMNI-7',
                      'subtitle': 'Karten im Messenger',
                    },
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      final p = await s.fetchFromPreviewService(
        'https://forge.deltastone.com/ticket/abc',
        homeserver: homeserver,
        accessToken: 'tok',
      );
      expect(p?.title, 'OMNI-7');
      expect(p?.url, 'https://forge.deltastone.com/ticket/abc');
      expect(p?.source, LinkPreviewSource.googleChatCard);
      expect(
        sent.single.url.toString(),
        'https://family-price.de/_matrix/provision/vorschau/v3/preview',
      );
      expect(sent.single.method, 'POST');
      expect(sent.single.headers['Authorization'], 'Bearer tok');

      // {} heißt: keine Karte, die App macht wie bisher weiter.
      expect(
        await s.fetchFromPreviewService(
          'https://forge.deltastone.com/settings',
          homeserver: homeserver,
          accessToken: 'tok',
        ),
        isNull,
      );
    });

    test('Vorschau-Dienst: Fehler wirft, damit die App zurückfällt', () async {
      final s = LinkPreviewService(
        persist: false,
        httpClient: MockClient((_) async => http.Response('', 404)),
      );
      await expectLater(
        s.fetchFromPreviewService(
          'https://forge.deltastone.com/ticket/abc',
          homeserver: Uri.parse('https://family-price.de'),
          accessToken: 'tok',
        ),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('Nur Forge und GitHub-PRs, Issues, Commits gehen an den Dienst', () {
      for (final url in [
        'https://forge.deltastone.com/ticket/abc',
        'https://forge.deltastone.com/wiki-pages/p/s',
        'https://github.com/denny99/messenger/pull/12',
        'https://github.com/deltastone/ds-forge/issues/5',
        'https://github.com/denny99/messenger/commit/2349ad0',
      ]) {
        expect(isPreviewServiceUrl(url), isTrue, reason: url);
      }
      for (final url in [
        'https://forge.deltastone.com/',
        'http://forge.deltastone.com/ticket/abc',
        'https://github.com/denny99/messenger',
        'https://example.org/ticket/1',
      ]) {
        expect(isPreviewServiceUrl(url), isFalse, reason: url);
      }
    });

    test('Login-Seite ergibt die Muster-Karte', () async {
      const url = 'https://forge.deltastone.com/ticket/862b7fbb-2b12';
      final s = service({url: html('<title>Login</title>')});
      final p = await s.fetch(url);
      expect(p?.source, LinkPreviewSource.pattern);
      expect(p?.kind, LinkPreviewKind.ticket);
      // Die Muster-Karte ist ein Rückfall: nach einer Stunde neu versuchen.
      expect(s.hasCachedResult(url), isTrue);
      now = now.add(const Duration(minutes: 61));
      expect(s.hasCachedResult(url), isFalse);
    });

    test(
      '404 ohne Muster ergibt nichts, Fehlschlag gilt eine Stunde',
      () async {
        final s = service({});
        expect(await s.fetch('https://nichts.example.com/'), isNull);
        expect(s.hasCachedResult('https://nichts.example.com/'), isTrue);
        now = now.add(const Duration(minutes: 61));
        expect(s.hasCachedResult('https://nichts.example.com/'), isFalse);
      },
    );

    test('Bild-URL ergibt eine Bildkarte', () async {
      final s = service({
        'https://img.example.com/a.png': http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'image/png'},
        ),
      });
      final p = await s.fetch('https://img.example.com/a.png');
      expect(p?.imageUrl, 'https://img.example.com/a.png');
      expect(p?.largeImage, isTrue);
    });
  });

  testWidgets('Karte zeigt Seite, Titel, Felder und Buttons', (tester) async {
    const preview = LinkPreview(
      url: 'https://forge.deltastone.com/ticket/1',
      source: LinkPreviewSource.googleChatCard,
      siteName: 'Forge',
      title: 'SCDEKV-12 Login reparieren',
      description: 'Ticket · In Arbeit',
      fields: [
        LinkPreviewField(label: 'Status', value: 'In Arbeit'),
        LinkPreviewField(kind: LinkPreviewFieldKind.author, value: 'Denny'),
      ],
      buttons: [
        LinkPreviewButton(
          label: 'In Forge öffnen',
          url: 'https://forge.deltastone.com/ticket/1',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) {
            final scheme = Theme.of(context).colorScheme;
            return Scaffold(
              body: LinkPreviewCard(
                preview: preview,
                textColor: scheme.onSurface,
                accentColor: scheme.primary,
              ),
            );
          },
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Forge'), findsOneWidget);
    expect(find.text('SCDEKV-12 Login reparieren'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);
    expect(find.text('Autor'), findsOneWidget);
    expect(find.text('In Forge öffnen'), findsOneWidget);
  });

  testWidgets('Muster-Karte zeigt die übersetzte Art', (tester) async {
    const preview = LinkPreview(
      url: 'https://github.com/deltastone/ds-common/pull/818',
      source: LinkPreviewSource.pattern,
      siteName: 'GitHub',
      title: 'deltastone/ds-common #818',
      kind: LinkPreviewKind.pullRequest,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: LinkPreviewCard(
              preview: preview,
              textColor: Theme.of(context).colorScheme.onSurface,
              accentColor: Theme.of(context).colorScheme.primary,
              allowRemoteImages: false,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('GitHub · Pull Request'), findsOneWidget);
    expect(find.text('deltastone/ds-common #818'), findsOneWidget);
  });

  testWidgets('Bild-Link, der nicht lädt, zeigt den Host', (tester) async {
    const preview = LinkPreview(
      url: 'https://img.example.com/a.webp',
      source: LinkPreviewSource.page,
      imageUrl: 'https://img.example.com/a.webp',
      largeImage: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: LinkPreviewCard(
              preview: preview,
              textColor: Theme.of(context).colorScheme.onSurface,
              accentColor: Theme.of(context).colorScheme.primary,
              // Ohne fremde Bilder greift der Rückfall sofort.
              allowRemoteImages: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('img.example.com'), findsOneWidget);
  });
}
