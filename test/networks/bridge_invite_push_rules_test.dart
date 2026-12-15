import 'package:fluffychat/networks/bridge_invite_push_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ohne Anmeldung; der Auswerter braucht nur die eigene ID.
class _Client extends Client {
  _Client(super.name, {required super.database});

  @override
  UserId? get userID => UserId('@denny:family-price.de');
}

void main() {
  const me = '@denny:family-price.de';
  late Room room;

  setUpAll(() async {
    final client = _Client(
      'x',
      database: await MatrixSdkDatabase.init(
        'x',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    room = Room(id: RoomId('!r:family-price.de'), client: client);
  });

  PushRuleSet ruleset() => PushRuleSet(
    override: [
      for (final entry in bridgeInviteSenderPatterns.entries)
        PushRule(
          ruleId: bridgeInviteRuleId(entry.key),
          default$: false,
          enabled: true,
          actions: const [],
          conditions: bridgeInviteConditions(me, entry.value),
        ),
      // Wie Synapse: Einladungen an mich melden.
      PushRule(
        ruleId: '.m.rule.invite_for_me',
        default$: true,
        enabled: true,
        actions: const ['notify'],
        conditions: [
          PushCondition(
            kind: 'event_match',
            key: 'type',
            pattern: 'm.room.member',
          ),
          PushCondition(
            kind: 'event_match',
            key: 'content.membership',
            pattern: 'invite',
          ),
          PushCondition(kind: 'event_match', key: 'state_key', pattern: me),
        ],
      ),
    ],
  );

  Event invite(String sender, {String stateKey = me}) => Event(
    type: EventTypes.RoomMember,
    content: const {'membership': 'invite'},
    senderId: UserId(sender),
    stateKey: stateKey,
    eventId: EventId('\$e'),
    originServerTs: DateTime(2026),
    room: room,
  );

  bool notifies(Event event) =>
      PushruleEvaluator.fromRuleset(ruleset()).match(event).notify;

  test('Einladungen von Bridge-Bots und Ghosts melden nichts', () {
    for (final sender in [
      '@emailbot:family-price.de',
      '@whatsappbot:family-price.de',
      '@googlechat_113553987613986430473:family-price.de',
      '@discord_199955248742137856:family-price.de',
      '@whatsapp_lid-28402719449306:family-price.de',
      '@claudecodebot:family-price.de',
      '@claudecode_6f1c2a3b-1111-4222-8333-444455556666:family-price.de',
    ]) {
      expect(notifies(invite(sender)), isFalse, reason: sender);
    }
  });

  test('Einladung eines echten Menschen meldet weiter', () {
    expect(notifies(invite('@marvin:family-price.de')), isTrue);
  });

  test('Einladung an jemand anderen bleibt unberührt', () {
    expect(
      notifies(
        invite('@emailbot:family-price.de', stateKey: '@other:family-price.de'),
      ),
      isFalse,
    );
  });
}
