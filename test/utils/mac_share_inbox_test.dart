import 'package:fluffychat/utils/mac_share_inbox.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sharedMediaFilesOf', () {
    test('Dateien, Text und Link in der Reihenfolge des Teilens', () {
      final files = sharedMediaFilesOf([
        {
          'type': 'file',
          'path': '/Group/Shared/a/Foto.jpeg',
          'mimeType': 'image/jpeg',
        },
        {'type': 'url', 'text': 'https://example.org/seite'},
        {
          'type': 'file',
          'path': '/Group/Shared/a/Film.mov',
          'mimeType': 'video/quicktime',
        },
        {'type': 'text', 'text': 'Hallo'},
        {'type': 'file', 'path': '/Group/Shared/a/Brief.pdf'},
      ]);
      expect(files.map((f) => f.type), [
        SharedMediaType.image,
        SharedMediaType.url,
        SharedMediaType.video,
        SharedMediaType.text,
        SharedMediaType.file,
      ]);
      expect(files.map((f) => f.path), [
        '/Group/Shared/a/Foto.jpeg',
        'https://example.org/seite',
        '/Group/Shared/a/Film.mov',
        'Hallo',
        '/Group/Shared/a/Brief.pdf',
      ]);
      expect(files.first.mimeType, 'image/jpeg');
      expect(files.last.mimeType, isNull);
    });

    test('Unbrauchbares fällt weg', () {
      expect(
        sharedMediaFilesOf([
          {'type': 'file'},
          {'type': 'text', 'text': '   '},
          {'type': 'url'},
          {'type': 'contact', 'text': 'x'},
          'kein Eintrag',
          null,
        ]),
        isEmpty,
      );
      expect(sharedMediaFilesOf(null), isEmpty);
    });
  });

  group('MacShareInbox.take', () {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(
      () => messenger.setMockMethodCallHandler(MacShareInbox.channel, null),
    );

    test('holt über den Kanal ab', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(MacShareInbox.channel, (call) async {
        calls.add(call.method);
        return [
          {'type': 'text', 'text': 'Notiz'},
          {
            'type': 'file',
            'path': '/Group/Shared/b/Bild.png',
            'mimeType': 'image/png',
          },
        ];
      });
      final files = await MacShareInbox.take();
      expect(calls, ['takeSharedItems']);
      expect(files.map((f) => f.path), ['Notiz', '/Group/Shared/b/Bild.png']);
      expect(files.last.type, SharedMediaType.image);
    });

    test('Fehler der nativen Seite: leere Liste', () async {
      messenger.setMockMethodCallHandler(
        MacShareInbox.channel,
        (call) async => throw PlatformException(code: 'kaputt'),
      );
      expect(await MacShareInbox.take(), isEmpty);
    });
  });
}
