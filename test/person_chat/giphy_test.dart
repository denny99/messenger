import 'dart:convert';

import 'package:fluffychat/person_chat/giphy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _key = 'secret-test-key';

final _response = jsonEncode({
  'data': [
    {
      'id': 'abc',
      'title': 'Winkende Katze GIF',
      'images': {
        'original': {
          'url': 'https://media.giphy.com/media/abc/giphy.gif',
          'width': '480',
          'height': '270',
        },
        'fixed_width_downsampled': {
          'url': 'https://media.giphy.com/media/abc/200w_d.gif',
        },
      },
    },
    {
      'id': 'nur-downsized',
      'images': {
        'original': {'url': 'https://x/o.gif', 'width': 'x'},
        'downsized': {'url': 'https://x/d.gif'},
      },
    },
    {
      'id': 'ohne-original',
      'images': {
        'downsized': {'url': 'https://x/d.gif'},
      },
    },
  ],
  'meta': {'status': 200},
});

void main() {
  test('baut Such- und Trending-URLs mit Schlüssel und pg-13', () {
    final giphy = GiphyClient(
      _key,
      httpClient: MockClient((_) async => http.Response('', 500)),
    );
    final search = giphy.searchUri('katze & hund', limit: 10);
    expect(search.scheme, 'https');
    expect(search.host, 'api.giphy.com');
    expect(search.path, '/v1/gifs/search');
    expect(search.queryParameters, {
      'api_key': _key,
      'rating': 'pg-13',
      'q': 'katze & hund',
      'limit': '10',
      'lang': 'de',
    });
    final trending = giphy.trendingUri();
    expect(trending.path, '/v1/gifs/trending');
    expect(trending.queryParameters['rating'], 'pg-13');
    expect(trending.queryParameters['limit'], '30');
    expect(trending.queryParameters.containsKey('q'), isFalse);
  });

  test('liest GIFs aus der Antwort (Vorschau, Original, Größe)', () async {
    Uri? requested;
    final giphy = GiphyClient(
      _key,
      httpClient: MockClient((request) async {
        requested = request.url;
        return http.Response(_response, 200);
      }),
    );
    final gifs = await giphy.search('katze');
    expect(requested?.queryParameters['q'], 'katze');
    expect(gifs, hasLength(2));
    final first = gifs.first;
    expect(first.id, 'abc');
    expect(first.title, 'Winkende Katze GIF');
    expect(first.previewUrl, 'https://media.giphy.com/media/abc/200w_d.gif');
    expect(first.url, 'https://media.giphy.com/media/abc/giphy.gif');
    expect(first.width, 480);
    expect(first.height, 270);
    expect(gifs[1].previewUrl, 'https://x/d.gif');
    expect(gifs[1].width, isNull);
    expect(gifs[1].title, '');
  });

  test('GIF übersteht den Weg durch die Zuletzt-Liste', () {
    final gif = GiphyClient.parseGifs(_response).first;
    final back = GiphyGif.tryDecode(jsonEncode(gif.toJson()))!;
    expect(back.id, gif.id);
    expect(back.url, gif.url);
    expect(back.previewUrl, gif.previewUrl);
    expect(back.width, 480);
    expect(GiphyGif.tryDecode('kein json'), isNull);
  });

  test('Fehler verraten den Schlüssel nicht', () async {
    final failing = GiphyClient(
      _key,
      httpClient: MockClient((_) async => http.Response('nope', 403)),
    );
    await expectLater(
      failing.trending(),
      throwsA(
        isA<GiphyException>()
            .having((e) => '$e', 'text', contains('403'))
            .having((e) => '$e', 'text', isNot(contains(_key))),
      ),
    );
    final offline = GiphyClient(
      _key,
      httpClient: MockClient(
        (request) async => throw http.ClientException('down', request.url),
      ),
    );
    await expectLater(
      offline.search('x'),
      throwsA(
        isA<GiphyException>().having(
          (e) => '$e',
          'text',
          isNot(contains(_key)),
        ),
      ),
    );
  });
}
