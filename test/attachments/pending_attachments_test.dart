import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('attachmentCaption', () {
    test('one attachment with text: the trimmed text is the caption', () {
      expect(
        attachmentCaption(attachmentCount: 1, text: '  Schau mal  '),
        'Schau mal',
      );
    });

    test('no caption without text', () {
      expect(attachmentCaption(attachmentCount: 1, text: '   '), isNull);
    });

    test('no caption for several attachments', () {
      expect(attachmentCaption(attachmentCount: 2, text: 'Urlaub'), isNull);
    });

    test('no caption for a /command', () {
      expect(attachmentCaption(attachmentCount: 1, text: '/me winkt'), isNull);
    });
  });

  group('attachmentKindOf', () {
    test('uses the mime type the file carries', () {
      final file = XFile.fromData(
        Uint8List(0),
        name: 'clip',
        mimeType: 'video/mp4',
      );
      expect(attachmentKindOf(file), AttachmentKind.video);
    });

    test('guesses from the name', () {
      expect(attachmentKindOf(XFile('/tmp/foto.JPG')), AttachmentKind.image);
      expect(attachmentKindOf(XFile('/tmp/ton.mp3')), AttachmentKind.audio);
      expect(attachmentKindOf(XFile('/tmp/rechnung.pdf')), AttachmentKind.file);
    });

    test('unknown files are plain files', () {
      expect(attachmentKindOfMimeType(null), AttachmentKind.file);
      expect(
        attachmentKindOf(XFile.fromData(Uint8List(0))),
        AttachmentKind.file,
      );
    });
  });

  test('imageXFileFromBytes names a pasted PNG', () async {
    final png = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
      0, 0, 0, 0,
    ]);
    final file = imageXFileFromBytes(
      png,
      now: DateTime.fromMillisecondsSinceEpoch(1234),
    );
    expect(file.mimeType, 'image/png');
    expect(file.name, 'image_1234.png');
    expect(attachmentKindOf(file), AttachmentKind.image);
    expect(await file.readAsBytes(), png);
  });

  test('namedXFileFromData keeps the name', () {
    final file = namedXFileFromData(
      Uint8List.fromList([1, 2, 3]),
      name: 'sticker.webp',
      mimeType: 'image/webp',
    );
    expect(file.name, 'sticker.webp');
    expect(attachmentKindOf(file), AttachmentKind.image);
  });
}
