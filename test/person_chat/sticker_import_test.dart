import 'dart:typed_data';

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/person_chat/sticker_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

Uint8List _png(int width, int height) {
  final image = img.Image(width: width, height: height, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(255, 0, 0, 0));
  image.setPixelRgba(0, 0, 0, 255, 0, 255);
  return img.encodePng(image);
}

void main() {
  test('Link: nur http und https mit Host', () {
    expect(
      parseStickerLink(' https://example.org/a.png '),
      Uri.parse('https://example.org/a.png'),
    );
    expect(parseStickerLink('http://example.org/a.png'), isNotNull);
    expect(parseStickerLink('ftp://example.org/a.png'), isNull);
    expect(parseStickerLink('example.org/a.png'), isNull);
    expect(parseStickerLink('https://'), isNull);
    expect(parseStickerLink(''), isNull);
  });

  test('Dateiname aus dem Link, mit passender Endung', () {
    expect(
      stickerFileNameFromUrl(
        Uri.parse('https://x.org/a/katze.png'),
        'image/png',
      ),
      'katze.png',
    );
    expect(
      stickerFileNameFromUrl(Uri.parse('https://x.org/get?id=1'), 'image/webp'),
      'get.webp',
    );
    expect(
      stickerFileNameFromUrl(Uri.parse('https://x.org/'), 'image/png'),
      'sticker.png',
    );
  });

  test('Kurzname: ohne Endung, ohne Leerzeichen, eindeutig', () {
    expect(stickerCodeFor('Katze mit Hut.png', {}), 'Katze_mit_Hut');
    expect(stickerCodeFor('katze.png', {'katze'}), 'katze_2');
    expect(stickerCodeFor('katze.png', {'katze', 'katze_2'}), 'katze_3');
    expect(stickerCodeFor('.png', {}), '.png');
    expect(stickerCodeFor('   ', {}), 'sticker');
  });

  test('Anzeigegröße: die längere Seite ist 256', () {
    expect(stickerDisplaySize(512, 512), (w: 256, h: 256));
    expect(stickerDisplaySize(1024, 512), (w: 256, h: 128));
    expect(stickerDisplaySize(100, 400), (w: 64, h: 256));
  });

  test('Neue Sticker kommen dazu, Paket und alte Sticker bleiben', () {
    final content = withAddedStickers(
      {
        'pack': {'display_name': 'Meine'},
        'images': {
          'alt': {'url': 'mxc://x/alt'},
        },
      },
      {
        'neu': {'url': 'mxc://x/neu'},
      },
    );
    expect(content['pack'], {'display_name': 'Meine'});
    expect(content['images'], {
      'alt': {'url': 'mxc://x/alt'},
      'neu': {'url': 'mxc://x/neu'},
    });
    expect(withAddedStickers(null, {'a': {}})['images'], {'a': {}});
  });

  group('Sticker vorbereiten', () {
    test('Großes PNG wird auf 512 verkleinert und bleibt transparent', () {
      final sticker = prepareSticker((
        name: 'gross.png',
        bytes: _png(1024, 512),
      ));
      expect(sticker.mimeType, 'image/png');
      expect((sticker.width, sticker.height), (512, 256));
      final decoded = img.decodePng(sticker.bytes)!;
      expect(decoded.width, 512);
      expect(decoded.hasAlpha, isTrue);
      expect(decoded.getPixel(300, 100).a, 0);
    });

    test('Kleines Bild bleibt, wie es ist', () {
      final bytes = _png(200, 100);
      final sticker = prepareSticker((name: 'klein.png', bytes: bytes));
      expect(sticker.bytes, same(bytes));
      expect((sticker.width, sticker.height), (200, 100));
    });

    test('Unlesbares bleibt ohne Größe', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final sticker = prepareSticker((name: 'x.heic', bytes: bytes));
      expect(sticker.bytes, same(bytes));
      expect(sticker.width, isNull);
    });
  });

  group('Laden vom Link', () {
    test('Ein Bild kommt mit Namen zurück', () async {
      final png = _png(10, 10);
      final image = await downloadStickerImage(
        L10nDe(),
        Uri.parse('https://x.org/sticker/katze'),
        httpClient: MockClient((_) async => http.Response.bytes(png, 200)),
      );
      expect(image.name, 'katze.png');
      expect(image.bytes, png);
    });

    test('Kein Bild oder Fehler: deutscher Text', () async {
      expect(
        () => downloadStickerImage(
          L10nDe(),
          Uri.parse('https://x.org/seite'),
          httpClient: MockClient(
            (_) async => http.Response(
              '<html></html>',
              200,
              headers: {'content-type': 'text/html'},
            ),
          ),
        ),
        throwsA('Unter dem Link liegt kein Bild.'),
      );
      expect(
        () => downloadStickerImage(
          L10nDe(),
          Uri.parse('https://x.org/weg.png'),
          httpClient: MockClient((_) async => http.Response('', 404)),
        ),
        throwsA('Der Link antwortet mit Fehler 404.'),
      );
    });
  });
}
