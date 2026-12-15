// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'person_chat_index_test',
      database: await MatrixSdkDatabase.init(
        'person_chat_index_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(String id, List<String> heroes) => Room(
    id: RoomId(id),
    client: client,
    membership: Membership.join,
    summary: RoomSummary.fromJson({
      'm.heroes': heroes,
      'm.joined_member_count': heroes.length + 1,
    }),
  );

  test('Raum-Schlüssel: hin und zurück, getrennt von Personen-Schlüsseln', () {
    const roomId = '!abc_DEF-1:example.org';
    final key = roomChatKey(roomId);
    expect(key, isNot(contains('=')));
    expect(roomIdOfPersonChatKey(key), roomId);
    expect(userIdOfPersonChatKey(key), isNull);
    final personKey = personChatKey(['@anna:example.org']);
    expect(roomIdOfPersonChatKey(personKey), isNull);
    expect(userIdOfPersonChatKey(personKey), '@anna:example.org');
  });

  group('PersonChatIndex.of', () {
    late Room dm;
    late Room group;
    late PersonChatIndex index;

    setUp(() {
      dm = room('!dm:x', ['@whatsapp_49171:x']);
      group = room('!gruppe:x', ['@a:x', '@b:x', '@c:x']);
      final chat = ContactChat.fromRoom(dm)!;
      final person = ContactPerson.fromChat(chat)..chats.add(chat);
      expect(ContactChat.fromRoom(group), isNull);
      index = PersonChatIndex.of(
        ContactIndex([person], const []),
        rooms: [dm, group],
      );
    });

    test('Einzelchat in nur einem Raum wird ein Personen-Chat', () {
      final chat = index.byRoomId[dm.id]!;
      expect(chat.isRoomOnly, isFalse);
      expect(chat.key, personChatKey(['@whatsapp_49171:x']));
      expect(chat.rooms.single, dm);
    });

    test('Gruppe bekommt einen Eintrag ohne Person', () {
      final chat = index.byRoomId[group.id]!;
      expect(chat.isRoomOnly, isTrue);
      expect(chat.person, isNull);
      expect(chat.key, roomChatKey(group.id));
      expect(chat.rooms.single, group);
      expect(chat.pendingNetworks, isEmpty);
      expect(index.collapse([dm, group]), [
        index.byRoomId[dm.id],
        index.byRoomId[group.id],
      ]);
    });

    test(
      'find() löst Raum-Schlüssel auf, auch ungeindexte über den Client',
      () {
        expect(
          index.find(roomChatKey(group.id)),
          same(index.byRoomId[group.id]),
        );
        // Der Einzelchat steht unter der Person, der Raum-Schlüssel führt hin.
        expect(index.find(roomChatKey(dm.id)), same(index.byRoomId[dm.id]));
        // Eben beigetreten, noch nicht im Index.
        final fresh = room('!neu:x', ['@a:x', '@b:x', '@c:x']);
        client.rooms.add(fresh);
        expect(index.find(roomChatKey(fresh.id)), isNull);
        final found = index.find(roomChatKey(fresh.id), client: client);
        expect(found?.isRoomOnly, isTrue);
        expect(found?.rooms.single, fresh);
        client.rooms.remove(fresh);
      },
    );
  });
}
