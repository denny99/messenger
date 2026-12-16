import 'package:fluffychat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:fluffychat/utils/stale_last_events.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'test_client.dart';

/// So schickt die Mail-Bridge eine Outlook-Mail (gekürzt, Raum „SIGNAL IDUNA“).
const _mailHtml = '''
<!DOCTYPE html>
<html xmlns:o="urn:schemas-microsoft-com:office:office">
<head>
<title>Neues Dokument</title>
<!--[if mso]><xml><o:OfficeDocumentSettings><o:PixelsPerInch>96</o:PixelsPerInch></o:OfficeDocumentSettings></xml><![endif]-->
<style type="text/css">
#outlook a { padding: 0; }
body { margin: 0; padding: 0; -webkit-text-size-adjust: 100%; }
</style>
<!--[if mso]><style>.mso-only { color: red; }</style><![endif]-->
</head>
<body>
<!-- Kopf -->
<table><tr><td><strong>Neues Dokument in Ihrem Postfach</strong></td></tr>
<tr><td>Guten Tag, ein neues Dokument liegt bereit.</td></tr></table>
<script>alert('x')</script>
</body>
</html>
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client client;
  late Room room;

  setUpAll(() async {
    client = await prepareTestClient(loggedIn: true);
    client.backgroundSync = false;
    room = Room(
      id: RoomId('!mail:example.com'),
      client: client,
      membership: Membership.join,
    );
  });

  Event event(Map<String, Object?> content, {String id = r'$1'}) =>
      Event.fromJson({
        'type': EventTypes.Message,
        'event_id': id,
        'room_id': room.id,
        'sender': '@email_a:example.com',
        'origin_server_ts': 1797000000000,
        'content': content,
      }, room);

  Map<String, Object?> html(String formatted, {String body = 'Mail'}) => {
    'msgtype': MessageTypes.Text,
    'body': body,
    'format': 'org.matrix.custom.html',
    'formatted_body': formatted,
  };

  group('stripHtmlDocumentParts', () {
    test('entfernt head, style, script, title und Kommentare', () {
      final cleaned = stripHtmlDocumentParts(_mailHtml);
      expect(cleaned, isNot(contains('#outlook')));
      expect(cleaned, isNot(contains('padding')));
      expect(cleaned, isNot(contains('mso')));
      expect(cleaned, isNot(contains('<!--')));
      expect(cleaned, isNot(contains('alert')));
      expect(cleaned, isNot(contains('<title')));
      expect(cleaned, contains('Neues Dokument in Ihrem Postfach'));
      expect(cleaned, contains('ein neues Dokument liegt bereit'));
    });

    test('lässt HTML ohne solche Teile unverändert', () {
      const plain = '<p>Hallo <b>du</b></p>';
      expect(hasHtmlDocumentParts(plain), isFalse);
      expect(stripHtmlDocumentParts(plain), same(plain));
      expect(hasHtmlDocumentParts('<header>x</header>'), isFalse);
      expect(hasHtmlDocumentParts('<STYLE>a{}</STYLE>'), isTrue);
    });
  });

  group('PlainTextBody', () {
    test('Textfassung einer Mail ohne CSS', () {
      final text = event(
        html(_mailHtml),
      ).calcLocalizedPlainText(const MatrixDefaultLocalizations());
      expect(text, startsWith('**Neues Dokument in Ihrem Postfach**'));
      expect(text, contains('ein neues Dokument liegt bereit'));
      expect(text, isNot(contains('#outlook')));
      expect(text, isNot(contains('{')));
      expect(text, isNot(contains('mso')));
      expect(text, isNot(contains('alert')));
    });

    test('ohne solche Teile dasselbe Event und derselbe Text wie im SDK', () {
      final e = event(html('<p>Hallo <b>du</b></p>'));
      expect(e.withoutHtmlDocumentParts, same(e));
      expect(
        e.calcLocalizedPlainText(
          const MatrixDefaultLocalizations(),
          hideReply: true,
        ),
        e.calcLocalizedBody(
          const MatrixDefaultLocalizations(),
          hideReply: true,
          plaintextBody: true,
        ),
      );
    });

    test('Bearbeitung: auch m.new_content wird aufgeräumt', () {
      final e = event({
        ...html('* <p>alt</p>', body: '* alt'),
        'm.new_content': html(_mailHtml),
        'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': r'$0'},
      });
      final text = e.calcUnlocalizedPlainText(hideEdit: true);
      expect(text, contains('Neues Dokument in Ihrem Postfach'));
      expect(text, isNot(contains('#outlook')));
    });

    test('Kopie behält ID, Absender, Zeit und Raum', () {
      final e = event(html(_mailHtml), id: r'$mail');
      final copy = e.withoutHtmlDocumentParts;
      expect(copy, isNot(same(e)));
      expect(copy.eventId, e.eventId);
      expect(copy.senderId, e.senderId);
      expect(copy.originServerTs, e.originServerTs);
      expect(copy.room, same(room));
      expect(e.formattedText, contains('#outlook'));
    });
  });

  group('alte Hinweise der Mail-Bridge', () {
    Event notice(String body, {String msgtype = MessageTypes.Notice}) =>
        event({'msgtype': msgtype, 'body': body});

    const optimized =
        'Optimized inline resources: moved 3 embedded data URLs to media.';
    const omitted =
        'Some embedded data URLs were too large or invalid and were '
        'omitted (2).';

    test('beide Muster als m.notice sind versteckt', () {
      for (final body in [optimized, omitted]) {
        final e = notice(body);
        expect(e.isHiddenBridgeNotice, isTrue, reason: body);
        expect(e.isVisibleInGui, isFalse, reason: body);
        expect(StaleLastEvents.isHiddenPreview(e), isTrue, reason: body);
        expect(
          StaleLastEvents.needsReplacement(e, client.roomPreviewLastEvents),
          isTrue,
          reason: body,
        );
      }
    });

    test('nur m.notice und nur genau diese Texte', () {
      expect(
        notice(optimized, msgtype: MessageTypes.Text).isHiddenBridgeNotice,
        isFalse,
      );
      expect(
        notice('Optimized inline resources').isHiddenBridgeNotice,
        isFalse,
      );
      expect(notice('Vorher: $optimized').isHiddenBridgeNotice, isFalse);
      final other = notice('Bridge restarted');
      expect(other.isHiddenBridgeNotice, isFalse);
      expect(other.isVisibleInGui, isTrue);
    });
  });
}
