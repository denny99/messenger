// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/networks/system_noise.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ohne Anmeldung; die Regel braucht nur die eigene ID.
class _Client extends Client {
  _Client(super.name, {required super.database});

  @override
  UserId? get userID => UserId(me);
}

const me = '@denny:x';
const mailBot = '@emailbot:x';
const waBot = '@whatsappbot:x';
const ghost = '@email_c2lnbmFs:x';
const anna = '@whatsapp_491701:x';
const ben = '@whatsapp_491702:x';
const carla = '@carla:x';

final created = DateTime(2026, 12, 1, 12);

void main() {
  late _Client client;
  var counter = 0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = _Client(
      'system_noise_test',
      database: await MatrixSdkDatabase.init(
        'system_noise_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Event event(
    Room room,
    String type, {
    required String sender,
    String? stateKey,
    Map<String, Object?> content = const {},
    Map<String, Object?>? prev,
    String? prevSender,
    Duration after = const Duration(hours: 1),
  }) => Event(
    type: type,
    content: content,
    senderId: UserId(sender),
    stateKey: stateKey,
    eventId: EventId('\$e${counter++}'),
    originServerTs: created.add(after),
    room: room,
    unsigned: {'prev_content': ?prev, 'prev_sender': ?prevSender},
  );

  Room makeRoom(String id, {required List<String> heroes, String? creator}) {
    final room = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
    );
    room.summary = RoomSummary.fromJson({
      'm.heroes': heroes,
      'm.joined_member_count': heroes.length + 1,
    });
    if (creator != null) {
      room.setState(
        event(
          room,
          EventTypes.RoomCreate,
          sender: creator,
          stateKey: '',
          after: Duration.zero,
        ),
      );
    }
    return room;
  }

  /// Mail-Chat mit einer Person, angelegt vom Bot der Mail-Bridge.
  Room mailChat() =>
      makeRoom('!mail:x', heroes: [ghost, mailBot], creator: mailBot);

  /// WhatsApp-Gruppe mit drei anderen, angelegt vom Bot.
  Room waGroup() =>
      makeRoom('!group:x', heroes: [anna, ben, carla], creator: waBot);

  Event member(
    Room room, {
    required String sender,
    required String target,
    required String membership,
    String? prevMembership,
    String? prevSender,
    Map<String, Object?> profile = const {},
    Map<String, Object?> prevProfile = const {},
    Duration after = const Duration(hours: 1),
  }) => event(
    room,
    EventTypes.RoomMember,
    sender: sender,
    stateKey: target,
    content: {'membership': membership, ...profile},
    prev: prevMembership == null
        ? null
        : {'membership': prevMembership, ...prevProfile},
    prevSender: prevSender,
    after: after,
  );

  group('versteckt', () {
    test('Chat erstellt vom Bridge-Bot, auch nicht in isVisibleInGui', () {
      final room = mailChat();
      final create = room.getState(EventTypes.RoomCreate) as Event;
      expect(create.isSystemNoise, isTrue);
      expect(create.isVisibleInGui, isFalse);
    });

    test('Verwaltung: Rechte, Verschlüsselung, Bridge-Zustand', () {
      final room = waGroup();
      for (final type in [
        EventTypes.RoomPowerLevels,
        EventTypes.RoomJoinRules,
        EventTypes.HistoryVisibility,
        EventTypes.Encryption,
        'm.room.server_acl',
        'm.bridge',
        'uk.half-shot.bridge',
      ]) {
        expect(
          event(room, type, sender: anna, stateKey: '').isSystemNoise,
          isTrue,
          reason: type,
        );
      }
    });

    test('Beitritt eines Ghosts im Einzelchat', () {
      final room = mailChat();
      final join = member(
        room,
        sender: ghost,
        target: ghost,
        membership: 'join',
        prevMembership: 'invite',
        after: const Duration(days: 3),
      );
      expect(join.isSystemNoise, isTrue);
      expect(join.isVisibleInGui, isFalse);
    });

    test('Beitritt eines Matrix-Nutzers im Einzelchat', () {
      final room = makeRoom('!dm:x', heroes: [carla]);
      expect(
        member(
          room,
          sender: carla,
          target: carla,
          membership: 'join',
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Einladung des eigenen Nutzers, auch in Gruppen', () {
      expect(
        member(
          mailChat(),
          sender: mailBot,
          target: me,
          membership: 'invite',
        ).isSystemNoise,
        isTrue,
      );
      expect(
        member(
          waGroup(),
          sender: anna,
          target: me,
          membership: 'invite',
          after: const Duration(days: 3),
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Mitgliedschaft des Bots, auch sein Verlassen', () {
      final room = waGroup();
      expect(
        member(
          room,
          sender: waBot,
          target: waBot,
          membership: 'join',
        ).isSystemNoise,
        isTrue,
      );
      expect(
        member(
          room,
          sender: waBot,
          target: waBot,
          membership: 'leave',
          prevMembership: 'join',
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Gruppe: erste Welle beim Anlegen', () {
      expect(
        member(
          waGroup(),
          sender: carla,
          target: carla,
          membership: 'join',
          after: const Duration(minutes: 2),
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Gruppe: Einladung vom Bot und Beitritt danach', () {
      final room = waGroup();
      expect(
        member(
          room,
          sender: waBot,
          target: carla,
          membership: 'invite',
        ).isSystemNoise,
        isTrue,
      );
      expect(
        member(
          room,
          sender: carla,
          target: carla,
          membership: 'join',
          prevMembership: 'invite',
          prevSender: waBot,
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Gruppe: Beitritt eines Ghosts (tritt die Bridge bei)', () {
      expect(
        member(
          waGroup(),
          sender: ben,
          target: ben,
          membership: 'join',
          prevMembership: 'invite',
          prevSender: anna,
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Gruppe: Name des Ghosts zum ersten Mal gesetzt', () {
      expect(
        member(
          waGroup(),
          sender: ben,
          target: ben,
          membership: 'join',
          prevMembership: 'join',
          profile: {'displayname': 'Ben'},
        ).isSystemNoise,
        isTrue,
      );
    });

    test('Name des Raums vom Bridge-Bot', () {
      expect(
        event(
          mailChat(),
          EventTypes.RoomName,
          sender: mailBot,
          stateKey: '',
          content: {'name': 'SIGNAL IDUNA'},
        ).isSystemNoise,
        isTrue,
      );
    });
  });

  group('sichtbar', () {
    test('Verlassen in einer Gruppe', () {
      final leave = member(
        waGroup(),
        sender: ben,
        target: ben,
        membership: 'leave',
        prevMembership: 'join',
      );
      expect(leave.isSystemNoise, isFalse);
      expect(leave.isVisibleInGui, isTrue);
    });

    test('Entfernen und Sperren, auch durch den Bot', () {
      final room = waGroup();
      expect(
        member(
          room,
          sender: waBot,
          target: ben,
          membership: 'leave',
          prevMembership: 'join',
        ).isSystemNoise,
        isFalse,
      );
      expect(
        member(
          room,
          sender: anna,
          target: ben,
          membership: 'ban',
          prevMembership: 'join',
        ).isSystemNoise,
        isFalse,
      );
    });

    test('Name des Raums von einem Ghost', () {
      final rename = event(
        waGroup(),
        EventTypes.RoomName,
        sender: anna,
        stateKey: '',
        content: {'name': 'Grillen'},
      );
      expect(rename.isSystemNoise, isFalse);
      expect(rename.isVisibleInGui, isTrue);
    });

    test('Gruppe: eine Person lädt jemanden ein', () {
      expect(
        member(
          waGroup(),
          sender: anna,
          target: ben,
          membership: 'invite',
        ).isSystemNoise,
        isFalse,
      );
    });

    test('Gruppe: Matrix-Nutzer tritt nach Einladung einer Person bei', () {
      expect(
        member(
          waGroup(),
          sender: carla,
          target: carla,
          membership: 'join',
          prevMembership: 'invite',
          prevSender: anna,
        ).isSystemNoise,
        isFalse,
      );
    });

    test('Gruppe: Person ändert ihren Namen', () {
      expect(
        member(
          waGroup(),
          sender: ben,
          target: ben,
          membership: 'join',
          prevMembership: 'join',
          profile: {'displayname': 'Benjamin'},
          prevProfile: {'displayname': 'Ben'},
        ).isSystemNoise,
        isFalse,
      );
    });

    test('Nachrichten und angeheftete Nachrichten', () {
      final room = mailChat();
      expect(
        event(
          room,
          EventTypes.Message,
          sender: ghost,
          content: {'msgtype': 'm.text', 'body': 'Hallo'},
        ).isSystemNoise,
        isFalse,
      );
      expect(
        event(
          room,
          EventTypes.RoomPinnedEvents,
          sender: ghost,
          stateKey: '',
        ).isSystemNoise,
        isFalse,
      );
    });
  });
}
