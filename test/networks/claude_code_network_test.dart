// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const bot = '@claudecodebot:family-price.de';
  const ghostA =
      '@claudecode_6f1c2a3b-1111-4222-8333-444455556666:family-price.de';
  const ghostB =
      '@claudecode_0a0b0c0d-2222-4333-8444-555566667777:family-price.de';

  late Client client;
  setUpAll(() async {
    client = Client(
      'claude_code_network_test',
      database: await MatrixSdkDatabase.init(
        'claude_code_network_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  /// Ein Einzelchat mit [partner], der in der Bridge [displayName] heißt; mit
  /// [title] als Raumname (bei Claude Code der Titel der Sitzung).
  Room dm(String id, String partner, String displayName, {String? title}) {
    final r = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
      summary: RoomSummary.fromJson({
        'm.heroes': [partner],
        'm.joined_member_count': 2,
      }),
    );
    r.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': displayName},
        senderId: UserId(partner),
        stateKey: partner,
      ),
    );
    if (title != null) {
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomName,
          content: {'name': title},
          senderId: UserId(bot),
          stateKey: '',
        ),
      );
    }
    return r;
  }

  test('Claude Code: an Ghost und Bot erkannt, Logo von „An Claude“', () {
    expect(ChatNetwork.ofUserId(ghostA), ChatNetwork.claudeCode);
    expect(ChatNetwork.claudeCode.label, 'Claude Code');
    expect(ChatNetwork.claudeCode.logoAsset, 'assets/networks/claude.png');
    // Die anderen Netze bleiben, wie sie waren.
    expect(ChatNetwork.teamspeak.logoAsset, 'assets/networks/teamspeak.png');
    expect(ChatNetwork.ofUserId('@teamspeak_0a1b:x'), ChatNetwork.teamspeak);
    expect(ChatNetwork.ofUserId('@claude:family-price.de'), ChatNetwork.matrix);
    expect(isBridgeBot(bot), isTrue);
    expect(isBridgeBot(ghostA), isFalse);
    expect(
      roomNetwork(dm('!s:x', ghostA, 'Claude · messenger')),
      ChatNetwork.claudeCode,
    );
  });

  test('Mail-Gruppe mit Namen und ohne Heroes ist E-Mail, nicht Matrix', () {
    final r = Room(
      id: RoomId('!mailgroup:x'),
      client: client,
      membership: Membership.join,
      summary: RoomSummary.fromJson({'m.joined_member_count': 4}),
    );
    for (final id in [
      '@denny:family-price.de',
      '@email_notifications=40github.com:family-price.de',
      '@email_subscribed=40noreply.github.com:family-price.de',
    ]) {
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomMember,
          content: {'membership': 'join'},
          senderId: UserId(id),
          stateKey: id,
        ),
      );
    }
    r.setState(
      StrippedStateEvent(
        type: EventTypes.RoomName,
        content: {'name': 'deltastone/bh-rental-service, Subscribed'},
        senderId: UserId('@emailbot:family-price.de'),
        stateKey: '',
      ),
    );
    expect(roomNetwork(r), ChatNetwork.email);
  });

  test('Sitzungen mit gleichem Namen bleiben getrennte Chats und werden '
      'niemandem zum Zusammenführen vorgeschlagen', () {
    final sessionA = dm(
      '!sitzung-a:x',
      ghostA,
      'Claude · messenger',
      title: 'Netz Claude Code einbauen',
    );
    final sessionB = dm(
      '!sitzung-b:x',
      ghostB,
      'Claude · messenger',
      title: 'Sticker sortieren',
    );
    // Ein echter Mensch, der zufällig genauso heißt.
    final person = dm(
      '!mensch:x',
      '@claude:family-price.de',
      'Claude · messenger',
    );
    final rooms = [sessionA, sessionB, person];
    client.rooms.addAll(rooms);
    addTearDown(() => rooms.forEach(client.rooms.remove));

    expect(ContactChat.fromRoom(sessionA), isNull);
    final contacts = buildContactIndex(client, const []);
    expect(contacts.people.map((p) => p.chats.single.userId), [
      '@claude:family-price.de',
    ]);
    expect(contacts.suggestions, isEmpty);

    final index = PersonChatIndex.of(contacts, rooms: rooms);
    final a = index.byRoomId[sessionA.id]!;
    final b = index.byRoomId[sessionB.id]!;
    expect(a.isRoomOnly, isTrue);
    expect(b.isRoomOnly, isTrue);
    expect(a.key, isNot(b.key));
    expect(a.name, 'Netz Claude Code einbauen');
    expect(b.name, 'Sticker sortieren');
    expect(a.networks, [ChatNetwork.claudeCode]);
    expect(index.byRoomId[person.id]!.isRoomOnly, isFalse);
    expect(index.collapse(rooms), hasLength(3));
  });
}
