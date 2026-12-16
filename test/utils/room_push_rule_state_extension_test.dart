// ignore_for_file: invalid_use_of_internal_member

import 'package:fluffychat/utils/room_push_rule_state_extension.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ohne Anmeldung; der Auswerter braucht nur die eigene ID.
class _Client extends Client {
  _Client(super.name, {required super.database});

  @override
  UserId? get userID => UserId('@denny:family-price.de');
}

/// Upstream-PR #3160: Weck-Regel für verschlüsselte Räume auf „nur
/// Erwähnungen“ und der Messenger-Abgleich beim Start.
void main() {
  const me = '@denny:family-price.de';
  late _Client client;

  Room encryptedRoom(String id, {Membership membership = Membership.join}) {
    final room = Room(id: RoomId(id), client: client, membership: membership);
    room.setState(
      Event(
        type: EventTypes.Encryption,
        content: const {'algorithm': AlgorithmTypes.megolmV1AesSha2},
        senderId: UserId(me),
        stateKey: '',
        eventId: EventId('\$enc$id'),
        originServerTs: DateTime(2026),
        room: room,
      ),
    );
    return room;
  }

  PushRule mentionsOnlyRule(String roomId) => PushRule(
    ruleId: roomId,
    default$: false,
    enabled: true,
    actions: const [],
  );

  PushRule wakeupRule(String roomId) => PushRule(
    ruleId: 'encrypted_wakeup.$roomId',
    default$: false,
    enabled: true,
    actions: const ['notify'],
    conditions: encryptedRoomWakeupConditions(roomId),
  );

  void setRules({
    List<PushRule> override = const [],
    List<PushRule> room = const [],
  }) {
    client.accountData['m.push_rules'] = BasicEvent(
      type: 'm.push_rules',
      content: {
        'global': PushRuleSet(
          override: [
            ...override,
            // Wie Synapse: Erwähnungen hervorheben.
            PushRule(
              ruleId: '.m.rule.is_user_mention',
              default$: true,
              enabled: true,
              actions: [
                'notify',
                {'set_tweak': 'highlight'},
              ],
              conditions: [
                PushCondition(
                  kind: 'event_property_contains',
                  key: r'content.m\.mentions.user_ids',
                  value: me,
                ),
              ],
            ),
          ],
          room: room,
          underride: [
            PushRule(
              ruleId: '.m.rule.encrypted',
              default$: true,
              enabled: true,
              actions: const ['notify'],
              conditions: [
                PushCondition(
                  kind: 'event_match',
                  key: 'type',
                  pattern: 'm.room.encrypted',
                ),
              ],
            ),
            PushRule(
              ruleId: '.m.rule.message',
              default$: true,
              enabled: true,
              actions: const ['notify'],
              conditions: [
                PushCondition(
                  kind: 'event_match',
                  key: 'type',
                  pattern: 'm.room.message',
                ),
              ],
            ),
          ],
        ).toJson(),
      },
    );
  }

  setUp(() async {
    client = _Client(
      'x',
      database: await MatrixSdkDatabase.init(
        'x',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  test('Weck-Regel weckt für Geheimtext, danach zählt nur die Erwähnung', () {
    const id = '!gruppe:family-price.de';
    final room = encryptedRoom(id);
    setRules(override: [wakeupRule(id)], room: [mentionsOnlyRule(id)]);
    expect(room.effectivePushRuleState, PushRuleState.mentionsOnly);
    expect(client.hasEncryptedRoomWakeupRule(id), isTrue);
    expect(client.isEncryptedRoomWakeupRule(wakeupRule(id)), isTrue);
    expect(client.isEncryptedRoomWakeupRule(mentionsOnlyRule(id)), isFalse);

    // client.pushruleEvaluator folgt erst dem Sync; hier direkt aus den Regeln.
    final evaluator = PushruleEvaluator.fromRuleset(client.globalPushRules!);
    Event event(String type, Map<String, Object?> content) => Event(
      type: type,
      content: content,
      senderId: UserId('@whatsapp_49170:family-price.de'),
      eventId: EventId('\$e'),
      originServerTs: DateTime(2026),
      room: room,
    );

    // So sieht der Server das Event: Weck-Regel → Push.
    expect(
      evaluator.match(event(EventTypes.Encrypted, const {})).notify,
      isTrue,
    );
    // Entschlüsselt ohne Erwähnung: Raum-Regel schweigt.
    final plain = evaluator.match(
      event(EventTypes.Message, const {'msgtype': 'm.text', 'body': 'Hallo'}),
    );
    expect(plain.notify, isFalse);
    expect(plain.highlight, isFalse);
    // Entschlüsselt mit Erwähnung: hervorgehoben.
    final mention = evaluator.match(
      event(EventTypes.Message, const {
        'msgtype': 'm.text',
        'body': 'Denny?',
        'm.mentions': {
          'user_ids': [me],
        },
      }),
    );
    expect(mention.highlight, isTrue);
  });

  test('Abgleich legt fehlende Weck-Regeln an und löscht überzählige', () {
    final muted = encryptedRoom('!stumm:family-price.de');
    final done = encryptedRoom('!fertig:family-price.de');
    final loud = encryptedRoom('!laut:family-price.de');
    final left = encryptedRoom(
      '!weg:family-price.de',
      membership: Membership.leave,
    );
    final plain = Room(
      id: RoomId('!klar:family-price.de'),
      client: client,
      membership: Membership.join,
    );
    client.rooms.addAll([muted, done, loud, left, plain]);
    setRules(
      override: [
        wakeupRule(done.id),
        wakeupRule(loud.id),
        wakeupRule(left.id),
        // Raum unbekannt (noch nicht geladen): bleibt stehen.
        wakeupRule('!unbekannt:family-price.de'),
      ],
      room: [
        mentionsOnlyRule(muted.id),
        mentionsOnlyRule(done.id),
        mentionsOnlyRule(left.id),
        // Unverschlüsselt: der Server wertet Erwähnungen selbst aus.
        mentionsOnlyRule(plain.id),
      ],
    );

    final changes = encryptedRoomWakeupRuleChanges(client, enabled: true);
    expect(
      changes,
      unorderedEquals([
        (roomId: muted.id, add: true),
        (roomId: loud.id, add: false),
        (roomId: left.id, add: false),
      ]),
    );

    // Abgeschaltet (iOS kann ohne Entitlement nicht verstecken): alle
    // Weck-Regeln weg, auch die unbekannter Räume, keine neuen.
    expect(
      encryptedRoomWakeupRuleChanges(client),
      unorderedEquals([
        (roomId: done.id, add: false),
        (roomId: loud.id, add: false),
        (roomId: left.id, add: false),
        (roomId: '!unbekannt:family-price.de', add: false),
      ]),
    );
  });
}
