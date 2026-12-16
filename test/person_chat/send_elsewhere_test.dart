// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/person_chat/send_elsewhere.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import '../utils/test_client.dart';

void main() {
  test('Über anderen Kanal: nur eigene Nachrichten, nur die anderen Räume '
      'der Person', () async {
    final client = await prepareTestClient(loggedIn: true);
    final me = client.userID!;
    Room room(String id) =>
        Room(id: RoomId(id), client: client, membership: Membership.join);
    final whatsapp = ContactChat(
      network: ChatNetwork.whatsapp,
      room: room('!wa:x'),
      userId: '@whatsapp_1:x',
      name: 'Anna',
    );
    final signal = ContactChat(
      network: ChatNetwork.signal,
      room: room('!sig:x'),
      userId: '@signal_1:x',
      name: 'Anna',
    );
    final left = ContactChat(
      network: ChatNetwork.telegram,
      room: Room(
        id: RoomId('!tg:x'),
        client: client,
        membership: Membership.leave,
      ),
      userId: '@telegram_1:x',
      name: 'Anna',
    );
    final chat = PersonChat('k', ContactPerson.fromChat(whatsapp), [
      whatsapp,
      signal,
      left,
    ]);
    Event message(
      String sender, {
      String type = EventTypes.Message,
      Map<String, Object?>? content,
    }) => Event(
      type: type,
      content: content ?? {'msgtype': MessageTypes.Text, 'body': 'Hallo Anna'},
      senderId: UserId(sender),
      eventId: EventId(r'$1'),
      originServerTs: DateTime.fromMillisecondsSinceEpoch(1),
      room: whatsapp.room,
    );

    expect(
      otherChannelsFor(chat, message(me), myUserId: me).map((c) => c.room.id),
      ['!sig:x'],
    );
    // Nachrichten der anderen, fremde Event-Typen, ohne eigene ID: nichts.
    expect(
      otherChannelsFor(chat, message('@whatsapp_1:x'), myUserId: me),
      isEmpty,
    );
    expect(
      otherChannelsFor(
        chat,
        message(me, type: EventTypes.Reaction),
        myUserId: me,
      ),
      isEmpty,
    );
    expect(otherChannelsFor(chat, message(me), myUserId: null), isEmpty);
    // Sticker gehen mit.
    expect(
      otherChannelsFor(
        chat,
        message(me, type: EventTypes.Sticker),
        myUserId: me,
      ),
      hasLength(1),
    );

    // Der Inhalt verliert den Bezug auf Antworten und Threads.
    final reply = message(
      me,
      content: {
        'msgtype': MessageTypes.Text,
        'body': 'Klar',
        'm.relates_to': {
          'm.in_reply_to': {'event_id': r'$0'},
        },
      },
    );
    expect(contentToSendElsewhere(reply, null), {
      'msgtype': MessageTypes.Text,
      'body': 'Klar',
    });
    expect(reply.content.containsKey('m.relates_to'), isTrue);
  });
}
