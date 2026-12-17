// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/person_chat/message_actions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const me = '@me:x';
const other = '@other:x';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'message_actions_test',
      database: await MatrixSdkDatabase.init(
        'message_actions_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room([String id = '!a:x']) =>
      Room(id: RoomId(id), client: client, membership: Membership.join);

  var counter = 0;
  Event event({
    Room? inRoom,
    String sender = me,
    String msgtype = MessageTypes.Text,
    String body = 'hallo',
    EventStatus status = EventStatus.synced,
    int at = 0,
    bool redacted = false,
  }) {
    counter++;
    return Event(
      type: EventTypes.Message,
      content: {'msgtype': msgtype, 'body': body},
      eventId: EventId('\$e$counter'),
      senderId: UserId(sender),
      originServerTs: DateTime.fromMillisecondsSinceEpoch(at),
      room: inRoom ?? room(),
      status: status,
      unsigned: redacted
          ? {
              'redacted_because': {
                'type': EventTypes.Redaction,
                'sender': other,
                'event_id': '\$r$counter',
                'origin_server_ts': 1,
                'content': {},
              },
            }
          : null,
    );
  }

  group('buildCopyText', () {
    test('eine Nachricht nur mit ihrem Text', () {
      expect(
        buildCopyText([(time: DateTime(2026), sender: 'Anna', body: 'Hallo')]),
        'Hallo',
      );
    });

    test('mehrere zeitlich sortiert mit Absender', () {
      expect(
        buildCopyText([
          (time: DateTime(2026, 1, 2), sender: 'Du', body: 'Zweite'),
          (time: DateTime(2026, 1, 1), sender: 'Anna', body: 'Erste'),
        ]),
        'Anna: Erste\n\nDu: Zweite',
      );
    });
  });

  group('insertMention', () {
    test('leeres Feld', () {
      final value = insertMention(TextEditingValue.empty, '@anna ');
      expect(value.text, '@anna ');
      expect(value.selection.baseOffset, 6);
    });

    test('ohne Schreibmarke ans Ende, mit Leerzeichen davor', () {
      final value = insertMention(
        const TextEditingValue(text: 'Hallo'),
        '@anna ',
      );
      expect(value.text, 'Hallo @anna ');
      expect(value.selection.baseOffset, value.text.length);
    });

    test('an der Schreibmarke, ersetzt Markiertes', () {
      final value = insertMention(
        const TextEditingValue(
          text: 'Hi XX, wie geht es?',
          selection: TextSelection(baseOffset: 3, extentOffset: 5),
        ),
        '@anna',
      );
      expect(value.text, 'Hi @anna, wie geht es?');
      expect(value.selection.baseOffset, 8);
    });
  });

  group('Bearbeiten', () {
    test('canEditMessage: eigene Texte, Notizen, keine Medien', () {
      expect(canEditMessage(event(), me), isTrue);
      expect(canEditMessage(event(msgtype: MessageTypes.Notice), me), isTrue);
      expect(canEditMessage(event(msgtype: MessageTypes.Image), me), isFalse);
      expect(canEditMessage(event(sender: other), me), isFalse);
      expect(canEditMessage(event(), null), isFalse);
      expect(canEditMessage(event(status: EventStatus.error), me), isFalse);
      expect(canEditMessage(event(redacted: true), me), isFalse);
    });

    test('lastEditableMessage: jüngste eigene Textnachricht', () {
      final newest = event(sender: other);
      final failed = event(status: EventStatus.error);
      final image = event(msgtype: MessageTypes.Image);
      final own = event(body: 'meine');
      final older = event(body: 'ältere');
      expect(
        lastEditableMessage([newest, failed, image, own, older], me),
        same(own),
      );
      expect(lastEditableMessage([newest], me), isNull);
    });
  });

  group('SelectionActions', () {
    test('leere Auswahl: nichts', () {
      final a = SelectionActions.of(const [], myUserId: me);
      expect(a.copy || a.delete || a.forward || a.info, isFalse);
    });

    test('eine eigene gesendete Textnachricht', () {
      final a = SelectionActions.of([event()], myUserId: me);
      expect(a.reply, isTrue);
      expect(a.edit, isTrue);
      expect(a.copy, isTrue);
      expect(a.delete, isTrue);
      expect(a.forward, isTrue);
      expect(a.info, isTrue);
      expect(a.report, isTrue);
      expect(a.save, isFalse);
      expect(a.sendAgain, isFalse);
    });

    test('fehlgeschlagene Nachricht: erneut senden oder verwerfen', () {
      final a = SelectionActions.of([
        event(status: EventStatus.error),
      ], myUserId: me);
      expect(a.sendAgain, isTrue);
      expect(a.delete, isTrue);
      expect(a.forward, isFalse);
      expect(a.report, isFalse);
      expect(a.reply, isFalse);
      expect(a.pin, isFalse);
    });

    test('mehrere aus verschiedenen Räumen', () {
      final a = SelectionActions.of([
        event(inRoom: room('!a:x')),
        event(inRoom: room('!b:x'), sender: other),
      ], myUserId: me);
      expect(a.copy, isTrue);
      expect(a.forward, isTrue);
      expect(a.reply || a.edit || a.pin || a.info || a.report, isFalse);
      // Fremde Nachricht ohne Moderationsrecht: nicht löschbar.
      expect(a.delete, isFalse);
    });

    test('Datei lässt sich speichern', () {
      final a = SelectionActions.of([
        event(msgtype: MessageTypes.File, sender: other),
      ], myUserId: me);
      expect(a.save, isTrue);
      expect(a.edit, isFalse);
    });

    test('Medium kopieren: nur einzelne, nicht gelöschte Medien', () {
      SelectionActions of(List<Event> events) =>
          SelectionActions.of(events, myUserId: me);
      final image = event(msgtype: MessageTypes.Image);
      expect(of([image]).copyMedia, isTrue);
      expect(of([event()]).copyMedia, isFalse);
      expect(of([image, event()]).copyMedia, isFalse);
      expect(
        of([event(msgtype: MessageTypes.Image, redacted: true)]).copyMedia,
        isFalse,
      );
    });

    test('copiesMediaOnly: ohne Beschriftung das Medium, sonst Text', () {
      final image = event(msgtype: MessageTypes.Image, body: 'a.png');
      expect(copiesMediaOnly(image, null), isTrue);
      image.content['filename'] = 'a.png';
      expect(copiesMediaOnly(image, null), isTrue);
      image.content['body'] = 'Urlaub!';
      expect(copiesMediaOnly(image, null), isFalse);
      expect(copiesMediaOnly(event(), null), isFalse);
    });

    test('Anheften nur mit Recht, angeheftet wird zu Lösen', () {
      final r = room('!pin:x');
      final e = event(inRoom: r);
      expect(SelectionActions.of([e], myUserId: me).pinned, isFalse);
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomPinnedEvents,
          content: {
            'pinned': [e.eventId],
          },
          senderId: UserId(me),
          stateKey: '',
        ),
      );
      final pinned = SelectionActions.of([e], myUserId: me);
      expect(pinned.pin, isTrue);
      expect(pinned.pinned, isTrue);
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomPowerLevels,
          content: {'state_default': 50},
          senderId: UserId(other),
          stateKey: '',
        ),
      );
      expect(SelectionActions.of([e], myUserId: me).pin, isFalse);
    });
  });
}
