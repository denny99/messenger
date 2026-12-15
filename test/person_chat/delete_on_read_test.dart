import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/person_chat/delete_on_read.dart';
import 'package:fluffychat/person_chat/delete_on_read_watcher.dart';
import 'package:fluffychat/person_chat/delete_on_read_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const me = '@denny:example.org';
const ghost = '@whatsapp_4917:example.org';

void main() {
  group('DeleteOnReadList', () {
    test('JSON hin und zurück', () {
      final list = DeleteOnReadList.empty
          .withAdded('!a:x', r'$1', 100)
          .withAdded('!a:x', r'$2', 200)
          .withAdded('!b:x', r'$3', 300);
      final json = list.toJson();
      expect(json, {
        'rooms': {
          '!a:x': {r'$1': 100, r'$2': 200},
          '!b:x': {r'$3': 300},
        },
      });
      final back = DeleteOnReadList.fromJson(json);
      expect(back.eventsIn('!a:x'), {r'$1': 100, r'$2': 200});
      expect(back.contains('!b:x', r'$3'), isTrue);
      expect(back.contains('!b:x', r'$1'), isFalse);
    });

    test('unbrauchbare Einträge fallen weg', () {
      expect(DeleteOnReadList.fromJson(null).isEmpty, isTrue);
      expect(DeleteOnReadList.fromJson({'rooms': 'x'}).isEmpty, isTrue);
      final list = DeleteOnReadList.fromJson({
        'rooms': {
          '!a:x': {r'$1': 'nicht-int', r'$2': 5},
          '!b:x': 'kaputt',
          '!c:x': <String, Object?>{},
        },
      });
      expect(list.rooms.keys, ['!a:x']);
      expect(list.eventsIn('!a:x'), {r'$2': 5});
    });

    test('Entfernen räumt leere Räume weg, unverändert bleibt identisch', () {
      final list = DeleteOnReadList.empty.withAdded('!a:x', r'$1', 1);
      expect(identical(list.withAdded('!a:x', r'$1', 1), list), isTrue);
      expect(identical(list.withRemoved('!a:x', [r'$9']), list), isTrue);
      expect(identical(list.withRemoved('!z:x', [r'$1']), list), isTrue);
      expect(list.withRemoved('!a:x', [r'$1']).isEmpty, isTrue);
    });
  });

  group('dueDeleteOnReadEvents', () {
    const pending = {r'$alt': 1000, r'$neu': 2000};

    Set<String> due(List<ReadReceiptMark> receipts) => dueDeleteOnReadEvents(
      pending: pending,
      receipts: receipts,
      ownUserId: me,
      ignoreUser: isBridgeBot,
    );

    test('Bestätigung auf der Nachricht selbst', () {
      expect(
        due([
          const ReadReceiptMark(userId: ghost, eventId: r'$alt', eventTs: null),
        ]),
        {r'$alt'},
      );
    });

    test('Bestätigung auf einem späteren Event deckt alle früheren ab', () {
      expect(
        due([
          const ReadReceiptMark(userId: ghost, eventId: r'$x', eventTs: 2500),
        ]),
        {r'$alt', r'$neu'},
      );
      expect(
        due([
          const ReadReceiptMark(userId: ghost, eventId: r'$x', eventTs: 1500),
        ]),
        {r'$alt'},
      );
    });

    test('Bestätigung auf einem früheren oder unbekannten Event nicht', () {
      expect(
        due([
          const ReadReceiptMark(userId: ghost, eventId: r'$x', eventTs: 999),
          const ReadReceiptMark(userId: ghost, eventId: r'$y', eventTs: null),
        ]),
        isEmpty,
      );
    });

    test('eigene Bestätigungen und Bridge-Bots zählen nicht', () {
      expect(
        due([
          const ReadReceiptMark(userId: me, eventId: r'$neu', eventTs: 2000),
          const ReadReceiptMark(
            userId: '@whatsappbot:example.org',
            eventId: r'$neu',
            eventTs: 2000,
          ),
        ]),
        isEmpty,
      );
    });
  });

  test('receiptMarksOf liest global und Hauptzeitleiste', () {
    final state = LatestReceiptState(
      global: LatestReceiptStateForTimeline(
        ownPrivate: null,
        ownPublic: LatestReceiptStateData(EventId(r'$eigen'), 5),
        latestOwnReceipt: LatestReceiptStateData(EventId(r'$eigen'), 5),
        otherUsers: {ghost: LatestReceiptStateData(EventId(r'$a'), 10)},
      ),
      mainThread: LatestReceiptStateForTimeline(
        ownPrivate: null,
        ownPublic: null,
        latestOwnReceipt: null,
        otherUsers: {'@b:x': LatestReceiptStateData(EventId(r'$b'), 20)},
      ),
    );
    expect(receiptEventIdsOf(state), {r'$a', r'$b'});
    final marks = receiptMarksOf(state, (id) => id == r'$a' ? 42 : null);
    expect(
      marks.map((m) => (m.userId, m.eventId, m.eventTs)),
      unorderedEquals([(ghost, r'$a', 42), ('@b:x', r'$b', null)]),
    );
  });

  test('Markierung im Inhalt', () {
    expect(isDeleteOnReadContent({deleteOnReadContentKey: true}), isTrue);
    expect(isDeleteOnReadContent({deleteOnReadContentKey: 'true'}), isFalse);
    expect(isDeleteOnReadContent({'body': 'x'}), isFalse);
  });

  test('Watcher liest die Liste aus den Account-Daten, Flamme bis zur '
      'Redaction', () async {
    final client = Client(
      'delete_on_read',
      database: await MatrixSdkDatabase.init(
        'delete_on_read',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    final watcher = DeleteOnReadWatcher.of(client);
    expect(identical(DeleteOnReadWatcher.of(client), watcher), isTrue);
    expect(watcher.list.isEmpty, isTrue);
    client.accountData[deleteOnReadAccountDataType] = BasicEvent(
      type: deleteOnReadAccountDataType,
      content: DeleteOnReadList.empty.withAdded('!a:x', r'$1', 7).toJson(),
    );
    expect(watcher.list.contains('!a:x', r'$1'), isTrue);

    final room = Room(id: RoomId('!a:x'), client: client);
    Event message({Map<String, Object?>? unsigned}) => Event(
      type: EventTypes.Message,
      content: {
        'msgtype': MessageTypes.Text,
        'body': 'geheim',
        deleteOnReadContentKey: true,
      },
      senderId: UserId(me),
      eventId: EventId(r'$1'),
      originServerTs: DateTime.fromMillisecondsSinceEpoch(7),
      room: room,
      unsigned: unsigned,
    );
    expect(DeleteOnReadMark.shows(message()), isTrue);
    expect(
      DeleteOnReadMark.shows(
        message(
          unsigned: {
            'redacted_because': {
              'type': EventTypes.Redaction,
              'event_id': r'$r',
              'sender': me,
              'origin_server_ts': 8,
              'content': <String, Object?>{},
            },
          },
        ),
      ),
      isFalse,
    );
  });
}
