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

  group('Chatliste: Vorschau, Reihenfolge, Netze', () {
    Event event(
      Room r,
      String id,
      int ts, {
      String type = EventTypes.Message,
    }) => Event.fromJson({
      'type': type,
      'event_id': id,
      'room_id': r.id,
      'sender': '@a:x',
      'origin_server_ts': ts,
      'content': {'msgtype': MessageTypes.Text, 'body': id},
    }, r);

    test('Vorschau: neueste lesbare Nachricht, nicht Versteckte oder '
        'nicht Entschlüsselte', () {
      final a = room('!va:x', ['@a:x']);
      final b = room('!vb:x', ['@a:x']);
      final c = room('!vc:x', ['@a:x']);
      expect(
        newestReadableIndex([
          event(a, r'$alt', 100),
          event(b, r'$reaktion', 300, type: EventTypes.Reaction),
          event(c, r'$verschl', 400, type: EventTypes.Encrypted),
        ]),
        0,
      );
      expect(
        newestReadableIndex([event(a, r'$alt', 100), event(b, r'$neu', 200)]),
        1,
      );
      expect(newestReadableIndex([null, null]), isNull);
    });

    test('Chats ohne Nachricht ans Ende, Reihenfolge sonst gleich', () {
      expect(emptyChatsLast([1, 2, 3, 4, 5, 6], (n) => n.isEven), [
        1,
        3,
        5,
        2,
        4,
        6,
      ]);
      expect(emptyChatsLast(<int>[], (n) => true), isEmpty);
    });

    test('ohne Nachricht heißt: keine oder nur versteckte Vorschau', () {
      final leer = room('!leer:x', ['@a:x']);
      final versteckt = room('!versteckt:x', ['@a:x']);
      // ignore: invalid_use_of_internal_member
      versteckt.lastEvent = event(
        versteckt,
        r'$r',
        1,
        type: EventTypes.Reaction,
      );
      final voll = room('!voll:x', ['@a:x']);
      // ignore: invalid_use_of_internal_member
      voll.lastEvent = event(voll, r'$m', 1);
      final wartet = room('!wartet:x', ['@a:x']);
      // ignore: invalid_use_of_internal_member
      wartet.lastEvent = event(wartet, r'$e', 1, type: EventTypes.Encrypted);
      expect(isEmptyChatListEntry(leer), isTrue);
      expect(isEmptyChatListEntry(versteckt), isTrue);
      expect(isEmptyChatListEntry(voll), isFalse);
      expect(isEmptyChatListEntry(wartet), isFalse);
      expect(
        emptyChatsLast<Object>([
          leer,
          voll,
          versteckt,
          wartet,
        ], isEmptyChatListEntry),
        [voll, wartet, leer, versteckt],
      );
    });

    test('rechts nur die Netze ohne das am Bild', () {
      const alle = [
        ChatNetwork.whatsapp,
        ChatNetwork.signal,
        ChatNetwork.email,
      ];
      expect(withoutBadgeNetwork(alle, ChatNetwork.signal), [
        ChatNetwork.whatsapp,
        ChatNetwork.email,
      ]);
      expect(withoutBadgeNetwork(alle, null), alle);
    });
  });
}
