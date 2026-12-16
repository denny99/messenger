// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/networks/teamspeak_join_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    client = Client(
      'bridge_bot_test',
      database: await MatrixSdkDatabase.init(
        'bridge_bot_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  /// Raum, in dem außer einem selbst nur der TeamSpeak-Bot sitzt, wie ein
  /// Kanal, in dem noch kein anderer geschrieben hat.
  Room botOnly(String id, {bool channel = false, String? ghost}) {
    final r = Room(id: RoomId(id), client: client, membership: Membership.join);
    r.summary = RoomSummary.fromJson({
      'm.heroes': ['@teamspeakbot:x', ?ghost],
      'm.joined_member_count': ghost == null ? 2 : 3,
    });
    if (channel) {
      r.setState(
        StrippedStateEvent(
          type: teamspeakChannelStateType,
          content: {'url': 'ts3server://klnmrvn.de?port=9987&cid=7'},
          senderId: UserId('@teamspeakbot:x'),
          stateKey: '',
        ),
      );
    }
    return r;
  }

  test('TeamSpeak-Bot ist kein Gegenüber', () {
    expect(isBridgeBot('@teamspeakbot:x'), isTrue);
    expect(directChatPartner(botOnly('!a:x', channel: true)), isNull);
    // Hat in einem Kanal erst ein TS-Nutzer geschrieben, ist er trotzdem nicht
    // das Gegenüber, sonst landen alle seine Kanäle in einem Personen-Chat.
    const ghost = '@teamspeak_0a1b:x';
    expect(
      directChatPartner(botOnly('!d:x', channel: true, ghost: ghost)),
      isNull,
    );
    expect(directChatPartner(botOnly('!e:x', ghost: ghost)), ghost);
  });

  test('TeamSpeak-Kanal ist kein Bot-Chat, der Chat mit dem Bot schon', () {
    expect(isBridgeBotChat(botOnly('!b:x', channel: true)), isFalse);
    expect(isBridgeBotChat(botOnly('!c:x')), isTrue);
  });

  group('Raum mit eigenem Namen', () {
    const rudolf = '@googlechat_123:x';
    Room named(String id, String name, {String? displayName}) {
      final r = Room(
        id: RoomId(id),
        client: client,
        membership: Membership.join,
      );
      r.summary = RoomSummary.fromJson({
        'm.heroes': [rudolf],
        'm.joined_member_count': 2,
      });
      if (name.isNotEmpty) {
        r.setState(
          StrippedStateEvent(
            type: EventTypes.RoomName,
            content: {'name': name},
            senderId: UserId(rudolf),
            stateKey: '',
          ),
        );
      }
      if (displayName != null) {
        r.setState(
          StrippedStateEvent(
            type: EventTypes.RoomMember,
            content: {'membership': 'join', 'displayname': displayName},
            senderId: UserId(rudolf),
            stateKey: rudolf,
          ),
        );
      }
      return r;
    }

    test('Termin-Chat mit einer Person ist kein Einzelchat', () {
      expect(
        directChatPartner(
          named(
            '!t:x',
            'F&E Förderung SOLUTIONS - 9. Dez.',
            displayName: 'Rudolf Martin',
          ),
        ),
        isNull,
      );
    });

    test('ohne Namen oder mit dem Namen des Gegenübers schon', () {
      expect(
        directChatPartner(named('!u:x', '', displayName: 'Rudolf Martin')),
        rudolf,
      );
      expect(
        directChatPartner(
          named('!v:x', 'Rudolf Martin (WA)', displayName: 'Rudolf Martin'),
        ),
        rudolf,
      );
      // Anzeigename unbekannt: lieber Einzelchat.
      expect(directChatPartner(named('!w:x', 'Weekly')), rudolf);
    });
  });
}
