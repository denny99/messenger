// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/utils/file_description.dart';
import 'package:fluffychat/utils/forwarded_notice.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// So schreibt mautrix-whatsapp die Marke in `formatted_body`.
const _notice = '<p data-mx-forwarded-notice><em>↷ Forwarded</em></p>';

/// Text, weitergeleitet (EnsureHasHTML macht aus dem Text HTML).
const _text = <String, Object?>{
  'msgtype': 'm.text',
  'body': '↷ Forwarded\n\nHallo *du*',
  'format': 'org.matrix.custom.html',
  'formatted_body': '${_notice}Hallo <strong>du</strong>',
};

/// Bild mit Bildtext, weitergeleitet.
const _captioned = <String, Object?>{
  'msgtype': 'm.image',
  'body': '↷ Forwarded\n\nUrlaub!',
  'filename': 'IMG_1.jpg',
  'format': 'org.matrix.custom.html',
  'formatted_body': '${_notice}Urlaub!',
  'url': 'mxc://x/bild',
};

/// Bild ohne Bildtext, weitergeleitet: die Marke allein ist der „Bildtext“.
const _bare = <String, Object?>{
  'msgtype': 'm.image',
  'body': '↷ Forwarded',
  'filename': 'IMG_1.jpg',
  'format': 'org.matrix.custom.html',
  'formatted_body': _notice,
  'url': 'mxc://x/bild',
};

void main() {
  group('stripForwardedNotice', () {
    test('Text: ohne Marke in body und formatted_body', () {
      expect(hasForwardedNotice(_text), isTrue);
      final stripped = stripForwardedNotice(_text)!;
      expect(stripped['body'], 'Hallo *du*');
      expect(stripped['formatted_body'], 'Hallo <strong>du</strong>');
      expect(stripped['format'], 'org.matrix.custom.html');
      expect(stripped['msgtype'], 'm.text');
    });

    test('Bild mit Text: der Text bleibt Bildtext', () {
      final stripped = stripForwardedNotice(_captioned)!;
      expect(stripped['body'], 'Urlaub!');
      expect(stripped['filename'], 'IMG_1.jpg');
      expect(stripped['formatted_body'], 'Urlaub!');
      expect(stripped['url'], 'mxc://x/bild');
    });

    test('Bild ohne Text: kein Bildtext, body ist der Dateiname', () {
      final stripped = stripForwardedNotice(_bare)!;
      expect(stripped['body'], 'IMG_1.jpg');
      expect(stripped['filename'], 'IMG_1.jpg');
      expect(stripped.containsKey('formatted_body'), isFalse);
      expect(stripped.containsKey('format'), isFalse);
    });

    test('Ohne HTML zählt nur die genaue Marke im body', () {
      final plain = {'msgtype': 'm.text', 'body': '↷ Forwarded\n\nHallo'};
      expect(stripForwardedNotice(plain)!['body'], 'Hallo');
      final alone = {'msgtype': 'm.text', 'body': '↷ Forwarded'};
      expect(stripForwardedNotice(alone)!['body'], '');
    });

    test('Normale Nachricht bleibt unberührt', () {
      final normal = {
        'msgtype': 'm.text',
        'body': 'Hallo',
        'format': 'org.matrix.custom.html',
        'formatted_body': '<p>Hallo</p>',
      };
      expect(hasForwardedNotice(normal), isFalse);
      expect(stripForwardedNotice(normal), isNull);
    });

    test('Beginnt nur mit dem Wort, ohne Marke: keine Weiterleitung', () {
      for (final body in [
        'Forwarded from Anna',
        'Forwarded\n\nHallo',
        '↷ Forwarded mail',
        '↷ Forwarded\nHallo',
        ' ↷ Forwarded',
      ]) {
        expect(
          hasForwardedNotice({'msgtype': 'm.text', 'body': body}),
          isFalse,
          reason: body,
        );
      }
      // HTML ohne den Absatz der Bridge: der body allein reicht nicht.
      expect(
        hasForwardedNotice({
          'msgtype': 'm.text',
          'body': '↷ Forwarded\n\nHallo',
          'format': 'org.matrix.custom.html',
          'formatted_body': '<p>↷ Forwarded</p><p>Hallo</p>',
        }),
        isFalse,
      );
    });
  });

  group('Event', () {
    late Client client;
    late Room room;
    setUpAll(() async {
      // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
      client = Client(
        'forwarded_notice_test',
        database: await MatrixSdkDatabase.init(
          'forwarded_notice_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
      room = Room(
        id: RoomId('!wa:x'),
        client: client,
        membership: Membership.join,
      );
    });

    Event event(Map<String, Object?> content) => Event(
      content: Map<String, Object?>.of(content),
      type: EventTypes.Message,
      eventId: EventId(r'$fwd'),
      senderId: UserId('@whatsapp_1:x'),
      originServerTs: DateTime(2026, 12, 16),
      room: room,
    );

    final i18n = MatrixLocals(L10nDe());

    test('isForwarded und withoutForwardedNotice', () {
      final fwd = event(_text);
      expect(fwd.isForwarded, isTrue);
      final shown = fwd.withoutForwardedNotice;
      expect(shown.isForwarded, isFalse);
      expect(shown.eventId, fwd.eventId);
      expect(shown.body, 'Hallo *du*');

      final normal = event({'msgtype': 'm.text', 'body': 'Hallo'});
      expect(normal.isForwarded, isFalse);
      expect(identical(normal.withoutForwardedNotice, normal), isTrue);
    });

    test('Klartext (Chatliste, Antwort, Mitteilung) ohne Marke', () {
      final text = event(_text).calcLocalizedPlainText(i18n, hideReply: true);
      expect(text, isNot(contains('Forwarded')));
      expect(text, contains('Hallo'));

      final bare = event(_bare).calcLocalizedPlainText(i18n);
      expect(bare, isNot(contains('Forwarded')));
    });

    test('Bildtext: ohne Text keiner, mit Text der Text', () {
      expect(event(_bare).fileDescription, isNull);
      expect(event(_captioned).fileDescription, 'Urlaub!');
    });
  });
}
