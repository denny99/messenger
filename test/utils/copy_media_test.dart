import 'dart:convert';
import 'dart:io';

import 'package:fluffychat/utils/copy_media.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

/// 1×1-GIF.
final _gif = base64Decode(
  'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
);
const _pngHeader = [0x89, 0x50, 0x4E, 0x47];

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const pasteboard = MethodChannel('pasteboard');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory temp;
  late List<MethodCall> calls;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('copy_media_test');
    calls = [];
    messenger.setMockMethodCallHandler(pasteboard, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
  });
  tearDown(() => temp.delete(recursive: true));

  test('safeFileName: kein Ordner, nie leer', () {
    expect(safeFileName('Rechnung 1.pdf'), 'Rechnung 1.pdf');
    expect(safeFileName('../../x.sh'), '.._.._x.sh');
    expect(safeFileName('..'), 'file');
    expect(safeFileName(''), 'file');
  });

  // Was als Bild geht, hängt an der Plattform; geprüft am Mac.
  group('am Mac', skip: !Platform.isMacOS, () {
    test('Bild geht als PNG in die Zwischenablage', () async {
      await copyMediaToClipboard(
        MatrixFile(bytes: _gif, name: 'a.webp', mimeType: 'image/webp'),
      );
      expect(calls.single.method, 'writeImage');
      expect((calls.single.arguments as Uint8List).take(4), _pngHeader);
    });

    test('Datei, GIF und unlesbares Bild gehen als Datei', () async {
      for (final (name, mime) in [
        ('a.pdf', 'application/pdf'),
        ('a.gif', 'image/gif'),
        ('a.svg', 'image/svg+xml'),
      ]) {
        calls.clear();
        final bytes = name == 'a.gif' ? _gif : Uint8List.fromList([1, 2, 3]);
        await copyMediaToClipboard(
          MatrixFile(bytes: bytes, name: name, mimeType: mime),
        );
        expect(calls.single.method, 'writeFiles', reason: name);
        final path = (calls.single.arguments as List).single as String;
        expect(path, endsWith('/$name'));
        expect(await File(path).readAsBytes(), bytes);
        // Die vorige Datei ist weg.
        expect(File(path).parent.listSync(), hasLength(1));
      }
    });

    test('Fehler der Zwischenablage kommt beim Aufrufer an', () async {
      messenger.setMockMethodCallHandler(
        pasteboard,
        (_) async => throw PlatformException(code: '0'),
      );
      await expectLater(
        copyMediaToClipboard(
          MatrixFile(
            bytes: Uint8List(1),
            name: 'a.pdf',
            mimeType: 'application/pdf',
          ),
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
