import 'package:matrix/matrix.dart';

/// Einladungen von Bridges (Bot und Ghosts) lösen keine Mitteilung aus: Das
/// Double-Puppet nimmt sie sowieso an, „Mail bridge bot möchte chatten“ ist
/// für nichts gut. Als Push-Regel auf dem Server, damit es für alle Geräte gilt
/// und gar kein Push verschickt wird.
///
/// Absender: `@…bot:…` (whatsappbot, emailbot, …) und die Ghosts der Netze.
const bridgeInviteSenderPatterns = <String, String>{
  'bot': '@*bot:*',
  'whatsapp': '@whatsapp_*',
  'signal': '@signal_*',
  'telegram': '@telegram_*',
  'discord': '@discord_*',
  'googlechat': '@googlechat_*',
  'steam': '@steam_*',
  'email': '@email_*',
  'teamspeak': '@teamspeak_*',
  'zuhause': '@zuhause_*',
};

const _rulePrefix = 'de.deltastone.bridge_invite.';

String bridgeInviteRuleId(String key) => '$_rulePrefix$key';

/// Die Bedingungen einer Regel: Einladung an [userId] von [senderPattern].
List<PushCondition> bridgeInviteConditions(
  String userId,
  String senderPattern,
) => [
  PushCondition(kind: 'event_match', key: 'type', pattern: 'm.room.member'),
  PushCondition(
    kind: 'event_match',
    key: 'content.membership',
    pattern: 'invite',
  ),
  PushCondition(kind: 'event_match', key: 'state_key', pattern: userId),
  PushCondition(kind: 'event_match', key: 'sender', pattern: senderPattern),
];

/// Legt fehlende Regeln an; vorhandene bleiben unberührt. Fehler nur ins Log.
Future<void> ensureBridgeInvitePushRules(Client client) async {
  final userId = client.userID;
  if (userId == null) return;
  final existing = {
    for (final rule in client.globalPushRules?.override ?? const <PushRule>[])
      rule.ruleId,
  };
  for (final entry in bridgeInviteSenderPatterns.entries) {
    final id = bridgeInviteRuleId(entry.key);
    if (existing.contains(id)) continue;
    try {
      await client.setPushRule(
        PushRuleKind.override,
        id,
        const [],
        conditions: bridgeInviteConditions(userId, entry.value),
      );
    } catch (e) {
      Logs().w('Push-Regel $id nicht angelegt', e);
    }
  }
}
