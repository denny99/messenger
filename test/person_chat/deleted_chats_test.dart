// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/person_chat/deleted_chats.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'deleted_chats_test',
      database: await MatrixSdkDatabase.init(
        'deleted_chats_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  final cleared = DateTime.fromMillisecondsSinceEpoch(1000000);

  Event eventAt(Room room, DateTime ts) => Event(
    eventId: EventId('\$e${ts.millisecondsSinceEpoch}'),
    senderId: UserId('@a:x'),
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'x'},
    room: room,
    originServerTs: ts,
  );

  test('Zeitpunkt aus den Account-Daten, nur für gelöschte Räume', () {
    final room = Room(id: RoomId('!weg:x'), client: client);
    final other = Room(id: RoomId('!da:x'), client: client);
    client.accountData[deletedChatsAccountDataType] = BasicEvent(
      type: deletedChatsAccountDataType,
      content: {'!weg:x': cleared.millisecondsSinceEpoch, '!kaputt:x': 'x'},
    );
    expect(chatClearedAt(room), cleared);
    expect(chatClearedAt(other), isNull);
    expect(clearedAtIn({'!kaputt:x': 'x'}, '!kaputt:x'), isNull);
    expect(clearedAtIn(null, '!weg:x'), isNull);
  });

  test('verborgen ist alles bis einschließlich zum Löschen', () {
    final room = Room(id: RoomId('!weg:x'), client: client);
    final before = eventAt(room, cleared.subtract(const Duration(hours: 1)));
    final exact = eventAt(room, cleared);
    final after = eventAt(room, cleared.add(const Duration(seconds: 1)));
    expect(isClearedEvent(before, cleared), isTrue);
    expect(isClearedEvent(exact, cleared), isTrue);
    expect(isClearedEvent(after, cleared), isFalse);
    expect(isClearedEvent(before, null), isFalse);
  });

  test('Nachladen endet, sobald der Verlauf bis zum Löschen reicht', () {
    final later = cleared.add(const Duration(minutes: 1));
    expect(reachedClear(later, cleared), isFalse);
    expect(reachedClear(cleared, cleared), isTrue);
    expect(reachedClear(later, null), isFalse);
    expect(reachedClear(null, cleared), isFalse);
  });

  group('withDeletedChats', () {
    test('ergänzt und behält den späteren Zeitpunkt', () {
      final merged = withDeletedChats(
        {'!a:x': 500, '!b:x': 100, '!kaputt:x': 'x'},
        {'!a:x': 300, '!b:x': 200, '!c:x': 50},
      );
      expect(merged, {'!a:x': 500, '!b:x': 200, '!c:x': 50});
    });

    test('ohne bisherige Daten', () {
      expect(withDeletedChats(null, {'!a:x': 1}), {'!a:x': 1});
    });

    test('über dem Höchstwert fallen die ältesten heraus', () {
      final merged = withDeletedChats(
        {'!alt:x': 1, '!mitte:x': 5},
        {'!neu:x': 9},
        max: 2,
      );
      expect(merged, {'!neu:x': 9, '!mitte:x': 5});
    });
  });

  test(
    'ein verlassener Raum ist über seinen Schlüssel nicht mehr zu finden',
    () {
      final left = Room(
        id: RoomId('!verlassen:x'),
        client: client,
        membership: Membership.leave,
      );
      final joined = Room(
        id: RoomId('!da:x'),
        client: client,
        membership: Membership.join,
      );
      client.rooms
        ..add(left)
        ..add(joined);
      addTearDown(
        () => client.rooms.removeWhere((r) => r == left || r == joined),
      );
      expect(
        PersonChatIndex.empty.find(roomChatKey('!verlassen:x'), client: client),
        isNull,
      );
      expect(
        PersonChatIndex.empty
            .find(roomChatKey('!da:x'), client: client)
            ?.rooms
            .single
            .id,
        '!da:x',
      );
    },
  );
}
