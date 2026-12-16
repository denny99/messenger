import 'dart:typed_data';

import 'package:fluffychat/person_chat/composer_actions.dart';
import 'package:fluffychat/person_chat/keyboard_stickers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final png = Uint8List.fromList([1, 2, 3, 4]);

  group('KeyboardSticker.fromMap', () {
    test('liest PNG, Größe und Beschreibung', () {
      final sticker = KeyboardSticker.fromMap({
        'png': png,
        'w': 320,
        'h': 160,
        'description': ' Katze mit Mütze ',
      })!;
      expect(sticker.png, png);
      expect(sticker.width, 320);
      expect(sticker.height, 160);
      expect(sticker.description, 'Katze mit Mütze');
    });

    test('ohne Beschreibung heißt er „Sticker“', () {
      expect(
        KeyboardSticker.fromMap({'png': png, 'w': 1, 'h': 1})!.description,
        'Sticker',
      );
      expect(
        KeyboardSticker.fromMap({
          'png': png,
          'w': 1,
          'h': 1,
          'description': '  ',
        })!.description,
        'Sticker',
      );
    });

    test('fehlt etwas, gibt es keinen Sticker', () {
      expect(KeyboardSticker.fromMap(null), isNull);
      expect(KeyboardSticker.fromMap({'w': 1, 'h': 1}), isNull);
      expect(
        KeyboardSticker.fromMap({'png': Uint8List(0), 'w': 1, 'h': 1}),
        isNull,
      );
      expect(KeyboardSticker.fromMap({'png': png, 'w': 0, 'h': 1}), isNull);
      expect(KeyboardSticker.fromMap({'png': png, 'w': 1}), isNull);
    });
  });

  test('Anzeigegröße: die längere Seite ist 256', () {
    KeyboardSticker sized(int w, int h) =>
        KeyboardSticker(png: png, width: w, height: h, description: 'x');
    expect(sized(512, 512).displaySize, (w: 256, h: 256));
    expect(sized(320, 160).displaySize, (w: 256, h: 128));
    expect(sized(100, 400).displaySize, (w: 64, h: 256));
    expect(sized(1000, 1).displaySize, (w: 256, h: 1));
  });

  test('der Sticker geht nur an das Feld mit dem Fokus', () {
    final composer = FocusNode();
    final search = FocusNode();
    Future<void> handler(KeyboardSticker _) async {}
    KeyboardStickers.register(composer, handler);
    addTearDown(() {
      KeyboardStickers.unregister(composer);
      composer.dispose();
      search.dispose();
    });

    expect(KeyboardStickers.handlerFor(composer), same(handler));
    expect(KeyboardStickers.handlerFor(search), isNull);
    expect(KeyboardStickers.handlerFor(null), isNull);
    KeyboardStickers.unregister(composer);
    expect(KeyboardStickers.handlerFor(composer), isNull);
  });

  group('keyboardStickerContent', () {
    final sticker = KeyboardSticker(
      png: png,
      width: 320,
      height: 320,
      description: 'Katze',
    );
    final uri = Uri.parse('mxc://example.org/abc');

    test('unverschlüsselt mit url', () {
      expect(keyboardStickerContent(sticker, uri), {
        'body': 'Katze',
        'info': {'mimetype': 'image/png', 'size': 4, 'w': 256, 'h': 256},
        'url': 'mxc://example.org/abc',
      });
    });

    test('verschlüsselt mit file statt url', () {
      final content = keyboardStickerContent(
        sticker,
        uri,
        encryption: EncryptedFile(
          data: Uint8List(4),
          k: 'key',
          iv: 'iv',
          sha256: 'hash',
        ),
      );
      expect(content.containsKey('url'), isFalse);
      final file = content['file']! as Map<String, Object?>;
      expect(file['url'], 'mxc://example.org/abc');
      expect(file['mimetype'], 'image/png');
      expect(file['iv'], 'iv');
      expect(file['hashes'], {'sha256': 'hash'});
      expect((file['key']! as Map)['k'], 'key');
    });
  });
}
