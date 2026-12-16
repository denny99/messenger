// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/apns_push.dart';
import 'package:fluffychat/utils/share_suggestions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client client;
  setUpAll(() async {
    // Ohne vodozemac, wie test/utils/siri_persons_test.dart.
    client = Client(
      'share_suggestions_test',
      database: await MatrixSdkDatabase.init(
        'share_suggestions_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  tearDown(() => client.rooms.clear());

  Room dm(String id, String ghost, {int? ts}) {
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
        'sender': ghost,
        'origin_server_ts': ts,
        'content': {'msgtype': MessageTypes.Text, 'body': 'Hallo'},
      }, room);
    }
    return room;
  }

  Room groupRoom(String id, {Membership membership = Membership.join}) => Room(
    id: RoomId(id),
    client: client,
    membership: membership,
    summary: RoomSummary.fromJson({
      'm.heroes': ['@whatsapp_1:x', '@whatsapp_2:x', '@whatsappbot:x'],
      'm.joined_member_count': 4,
    }),
  );

  /// Eine Person mit den Einzelchats [rooms], dazu die Räume [others].
  PersonChatIndex indexOf(
    List<Room> rooms, {
    List<Room> others = const [],
    bool ready = true,
  }) {
    final chats = [for (final r in rooms) ContactChat.fromRoom(r)!];
    final person = ContactPerson.fromChat(chats.first)..chats.addAll(chats);
    return PersonChatIndex.of(
      ContactIndex([person], const []),
      rooms: [...rooms, ...others],
      ready: ready,
    );
  }

  Event sent(Room room, {EventStatus status = EventStatus.sent}) =>
      Event.fromJson({
        'type': EventTypes.Message,
        'event_id': '\$neu',
        'room_id': room.id,
        'sender': '@ich:x',
        'origin_server_ts': 1,
        'content': {'msgtype': MessageTypes.Text, 'body': 'Hi'},
        'unsigned': {messageSendingStatusKey: status.intValue},
      }, room);

  group('shareSuggestionOf', () {
    test('Personen-Chat: eine Kennung je Person, egal über welches Netz', () {
      final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
      final whatsapp = dm('!wa:x', '@whatsapp_4917:x', ts: 300);
      final index = indexOf([signal, whatsapp]);
      final key = index.byRoomId[signal.id]!.key;

      final viaSignal = shareSuggestionOf(signal, index)!;
      final viaWhatsapp = shareSuggestionOf(whatsapp, index)!;
      expect(viaSignal.conversation, 'person:$key');
      expect(viaWhatsapp.conversation, viaSignal.conversation);
      expect(viaSignal.isGroup, isFalse);
      expect(viaSignal.recipients.single.id, 'person:$key');
      expect(viaWhatsapp.directUserId, '@whatsapp_4917:x');

      final args = viaWhatsapp.toChannel(
        clientName: 'konto',
        eventId: r'$e',
        image: Uint8List.fromList([1]),
      );
      expect(args['conversation'], 'person:$key');
      expect(args['room'], '!wa:x');
      expect(args['user'], '@whatsapp_4917:x');
      expect(args['client'], 'konto');
      expect(args['group'], isFalse);
      expect(args['image'], isA<Uint8List>());
    });

    test('Gruppe: Raum-ID, Mitglieder ohne Bridge-Bot', () {
      final gruppe = groupRoom('!g:x');
      final suggestion = shareSuggestionOf(
        gruppe,
        indexOf([dm('!dm:x', '@anna:x')], others: [gruppe]),
      )!;
      expect(suggestion.conversation, '!g:x');
      expect(suggestion.isGroup, isTrue);
      expect(suggestion.recipients.map((r) => r.id), [
        '@whatsapp_1:x',
        '@whatsapp_2:x',
      ]);
      expect(
        suggestion.toChannel(clientName: 'k', eventId: '').keys,
        isNot(contains('user')),
      );
    });

    test('kein Vorschlag vor dem fertigen Index und für verlassene Räume', () {
      final anna = dm('!dm:x', '@anna:x');
      expect(shareSuggestionOf(anna, indexOf([anna], ready: false)), isNull);
      final weg = groupRoom('!weg:x', membership: Membership.leave);
      expect(shareSuggestionOf(weg, indexOf([anna])), isNull);
    });
  });

  test('nur eben selbst gesendete Nachrichten zählen', () {
    final gruppe = groupRoom('!g:x');
    expect(isOwnSentMessage(sent(gruppe), '@ich:x'), isTrue);
    // Aus dem Sync (auch von einem anderen Gerät) oder noch unterwegs: nein.
    expect(
      isOwnSentMessage(sent(gruppe, status: EventStatus.synced), '@ich:x'),
      isFalse,
    );
    expect(
      isOwnSentMessage(sent(gruppe, status: EventStatus.sending), '@ich:x'),
      isFalse,
    );
    expect(isOwnSentMessage(sent(gruppe), '@anna:x'), isFalse);
  });

  test('Verlassen löscht die Person erst mit ihrem letzten Chat', () {
    final signal = dm('!signal:x', '@signal_marvin:x');
    final whatsapp = dm('!wa:x', '@whatsapp_4917:x');
    final index = indexOf([signal, whatsapp]);
    final person = 'person:${index.byRoomId[signal.id]!.key}';
    expect(conversationsOfLeftRoom('!signal:x', index), ['!signal:x']);
    whatsapp.membership = Membership.leave;
    expect(conversationsOfLeftRoom('!signal:x', index), ['!signal:x', person]);
    expect(conversationsOfLeftRoom('!g:x', index), ['!g:x']);

    final leave = Event.fromJson({
      'type': EventTypes.RoomMember,
      'event_id': r'$leave',
      'room_id': '!g:x',
      'sender': '@ich:x',
      'state_key': '@ich:x',
      'origin_server_ts': 1,
      'content': {'membership': 'leave'},
    }, groupRoom('!g:x'));
    expect(isOwnLeave(leave, '@ich:x'), isTrue);
    expect(isOwnLeave(leave, '@anna:x'), isFalse);
  });

  group('Teilen über einen Vorschlag', () {
    test('Person: in ihren Standard-Kanal, Gruppe: in den Raum', () {
      final signal = dm('!signal:x', '@signal_marvin:x', ts: 100);
      final whatsapp = dm('!wa:x', '@whatsapp_4917:x', ts: 300);
      final gruppe = groupRoom('!g:x');
      client.rooms.addAll([signal, whatsapp, gruppe]);
      final index = indexOf([signal, whatsapp], others: [gruppe]);
      final key = index.byRoomId[signal.id]!.key;

      expect(
        sharedConversationRoute([client], 'person:$key', indexOf: (_) => index),
        '/rooms/!wa:x?client=share_suggestions_test',
      );
      expect(
        sharedConversationRoute([client], '!g:x', indexOf: (_) => index),
        '/rooms/!g:x?client=share_suggestions_test',
      );
      // Unbekannt (Chat gelöscht, Person zusammengeführt): Auswahl wie bisher.
      expect(
        sharedConversationRoute([client], '!fremd:x', indexOf: (_) => index),
        isNull,
      );
      expect(
        sharedConversationRoute([client], 'person:weg', indexOf: (_) => index),
        isNull,
      );
    });

    test('der Kanal liefert die Kennung nur einmal', () async {
      const channel = MethodChannel('com.deltastone.chat/apns');
      String? stored = '!g:x';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method != 'takeSharedConversation') return null;
            final value = stored;
            stored = null;
            return value;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      expect(await ApnsPush.takeSharedConversation(), '!g:x');
      expect(await ApnsPush.takeSharedConversation(), isNull);
    });
  });
}
