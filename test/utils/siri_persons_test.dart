// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:convert';

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/notifications/push_helper.dart';
import 'package:fluffychat/utils/siri_persons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac, wie test/person_chat/person_chat_index_test.dart.
    client = Client(
      'siri_persons_test',
      database: await MatrixSdkDatabase.init(
        'siri_persons_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  /// Einzelchat mit [ghost]; die letzte Nachricht kommt von [sender] zur
  /// Zeit [ts] (ohne [ts] keine Nachricht).
  Room dm(String id, String ghost, {int? ts, String? sender}) {
    final room = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
      summary: RoomSummary.fromJson({
        'm.heroes': [ghost],
        'm.joined_member_count': 2,
      }),
    );
    if (ts != null) {
      room.lastEvent = Event.fromJson({
        'type': EventTypes.Message,
        'event_id': '\$$id',
        'room_id': id,
        'sender': sender ?? ghost,
        'origin_server_ts': ts,
        'content': {'msgtype': MessageTypes.Text, 'body': 'Hallo'},
      }, room);
    }
    return room;
  }

  Room groupRoom(String id) => Room(
    id: RoomId(id),
    client: client,
    membership: Membership.join,
    summary: RoomSummary.fromJson({
      'm.heroes': ['@a:x', '@b:x', '@c:x'],
      'm.joined_member_count': 4,
    }),
  );

  /// Eine Person mit den Einzelchats [rooms] (wie eine Zusammenführung).
  PersonChatIndex indexOf(List<Room> rooms, {List<Room> others = const []}) {
    final chats = [for (final r in rooms) ContactChat.fromRoom(r)!];
    final person = ContactPerson.fromChat(chats.first)..chats.addAll(chats);
    return PersonChatIndex.of(
      ContactIndex([person], const []),
      rooms: [...rooms, ...others],
    );
  }

  group('siriPersonRoom', () {
    test('wählt den Kanal wie der Personen-Chat: neueste eingehende '
        'Nachricht', () {
      final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
      final whatsapp = dm('!wa:x', '@whatsapp_4917:x', ts: 300);
      final index = indexOf([signal, whatsapp]);
      final chat = index.byRoomId[signal.id]!;
      expect(chat.rooms, hasLength(2));

      final room = siriPersonRoom(client, chat.key, index: index);
      expect(room, whatsapp);
      expect(room, defaultChannelRoom(chat.rooms, client.userID));
      // Auch über einen alten Schlüssel (kleinste MXID eines Geistes).
      expect(
        siriPersonRoom(
          client,
          personChatKey(['@whatsapp_4917:x']),
          index: index,
        ),
        whatsapp,
      );
    });

    test('Gruppen und Unbekannte haben keinen Kanal', () {
      final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
      final gruppe = groupRoom('!gruppe:x');
      final index = indexOf([signal], others: [gruppe]);
      expect(
        siriPersonRoom(client, roomChatKey(gruppe.id), index: index),
        isNull,
      );
      expect(
        siriPersonRoom(client, personChatKey(['@carl:x']), index: index),
        isNull,
      );
    });
  });

  test('defaultChannelRoom: eigene Nachrichten wählen keinen Kanal', () {
    final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
    final whatsapp = dm('!wa:x', '@whatsapp_4917:x', ts: 300, sender: '@ich:x');
    expect(defaultChannelRoom([signal, whatsapp], '@ich:x'), signal);
    // Ohne eingehende Nachricht: der mit der neuesten Aktivität.
    expect(defaultChannelRoom([whatsapp], '@ich:x'), whatsapp);
  });

  test('defaultChannelRoom: Meldungen der Bridge-Bots wählen keinen Kanal', () {
    final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
    final mail = dm(
      '!mail:x',
      '@email_marvin:x',
      ts: 300,
      sender: '@emailbot:x',
    );
    expect(defaultChannelRoom([signal, mail], '@ich:x'), signal);
    // Eigene Nachricht über Signal, im Mail-Raum nur der Bot: Signal.
    final ownSignal = dm(
      '!signal2:x',
      '@signal_marvin:x',
      ts: 200,
      sender: '@ich:x',
    );
    expect(defaultChannelRoom([ownSignal, mail], '@ich:x'), ownSignal);
  });

  test('siriPersonMapping: Geister je Person, ohne Gruppen, begrenzt', () {
    final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
    final whatsapp = dm('!wa:x', '@whatsapp_4917:x', ts: 300);
    final index = indexOf([signal, whatsapp], others: [groupRoom('!gruppe:x')]);
    final key = index.byRoomId[signal.id]!.key;
    final name = index.byRoomId[signal.id]!.name;

    final mapping = siriPersonMapping({'konto': index});
    expect(mapping, {
      '@signal_marvin:x': {'person': key, 'name': name, 'client': 'konto'},
      '@whatsapp_4917:x': {'person': key, 'name': name, 'client': 'konto'},
    });
    expect(siriPersonMapping({'konto': index}, max: 1), hasLength(1));

    final json = jsonEncode(mapping);
    expect(membersOf(json, 'konto', key), {
      '@signal_marvin:x',
      '@whatsapp_4917:x',
    });
    expect(membersOf(json, 'anderes', key), isEmpty);
    expect(membersOf('kaputt', 'konto', key), isEmpty);
    expect(membersOf(null, 'konto', key), isEmpty);
  });

  test('Nutzlast an eine Person', () {
    final payload = FluffyChatPushPayload.fromString('konto|person:S2V5|');
    expect(payload.clientName, 'konto');
    expect(payload.roomId, '${siriPersonPrefix}S2V5');
    expect(payload.eventId, isNull);
  });
}
