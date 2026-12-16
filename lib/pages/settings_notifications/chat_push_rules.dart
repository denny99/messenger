import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Messenger: Push-Regeln, die zu einem einzelnen Chat gehören. Das SDK legt
/// sie mit der Raum-ID als Regel-ID an (`Room.setPushRuleState`): „Stumm“ als
/// Override-Regel, „nur Erwähnungen“ als Raum-Regel. Die Seite
/// „Benachrichtigungen“ zeigt sie mit Namen und Bild des Chats statt als
/// „Unbekannte Push-Regel '!…'“.
class ChatPushRule {
  final String roomId;
  final PushRuleKind kind;

  const ChatPushRule(this.roomId, this.kind);

  /// [PushRuleState.dontNotify] oder [PushRuleState.mentionsOnly].
  PushRuleState get state => kind == PushRuleKind.override
      ? PushRuleState.dontNotify
      : PushRuleState.mentionsOnly;

  @override
  bool operator ==(Object other) =>
      other is ChatPushRule && other.roomId == roomId && other.kind == kind;

  @override
  int get hashCode => Object.hash(roomId, kind);
}

/// Ob [rule] zu einem einzelnen Chat gehört (Regel-ID = Raum-ID).
bool isChatPushRule(PushRule rule) => rule.ruleId.startsWith('!');

/// Die wirksamen Chat-Regeln aus [rules]: zuerst die stummen Chats, dann die
/// mit „nur Erwähnungen“. Ausgeschaltete Regeln wirken nicht und fehlen; eine
/// Raum-Regel neben einer Override-Regel desselben Chats zählt nicht, die
/// Override-Regel gewinnt.
List<ChatPushRule> chatPushRulesOf(PushRuleSet? rules) {
  final muted = [
    for (final rule in rules?.override ?? const <PushRule>[])
      if (rule.enabled && isChatPushRule(rule))
        ChatPushRule(rule.ruleId, PushRuleKind.override),
  ];
  final mutedIds = {for (final rule in muted) rule.roomId};
  return [
    ...muted,
    for (final rule in rules?.room ?? const <PushRule>[])
      if (rule.enabled &&
          isChatPushRule(rule) &&
          !mutedIds.contains(rule.ruleId) &&
          !rule.actions.contains('notify'))
        ChatPushRule(rule.ruleId, PushRuleKind.room),
  ];
}

/// Nimmt die Regel weg, der Chat meldet sich wieder normal. Für einen
/// bekannten Raum über [Room.setPushRuleState] (räumt auch die Weck-Regel
/// auf), sonst direkt am Server.
Future<void> resetChatPushRule(Client client, ChatPushRule rule) async {
  final room = client.getRoomById(RoomId(rule.roomId));
  if (room != null) {
    await room.setPushRuleState(PushRuleState.notify);
    return;
  }
  await client.deletePushRule(rule.kind, rule.roomId);
}

/// Eine Zeile je Chat-Regel: Bild, Name, Zustand, Knopf zum Zurücksetzen.
class ChatPushRuleTile extends StatelessWidget {
  final Client client;
  final ChatPushRule rule;
  final VoidCallback? onReset;
  final VoidCallback? onOpen;

  const ChatPushRuleTile({
    required this.client,
    required this.rule,
    this.onReset,
    this.onOpen,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final room = client.getRoomById(RoomId(rule.roomId));
    final gone = room == null || room.membership == Membership.leave;
    final name = gone
        ? l10n.notificationChatGone
        : room.getDisplayNameWithoutBots(MatrixLocals(l10n));
    return ListTile(
      leading: gone
          // Ohne Raum kein Bild; Avatar würde trotzdem ein MxcImage bauen.
          ? const CircleAvatar(
              radius: Avatar.defaultSize / 2,
              child: Icon(Icons.chat_bubble_outline),
            )
          : Avatar(mxContent: room.avatar, name: name),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      // Ändert sich der Zustand, blendet der Text über.
      subtitle: MotionFade(
        child: Text(
          rule.state == PushRuleState.dontNotify
              ? l10n.notificationChatMuted
              : l10n.notificationChatMentionsOnly,
          key: ValueKey(rule.state),
        ),
      ),
      onTap: gone ? null : onOpen,
      trailing: IconButton(
        tooltip: l10n.notificationChatReset,
        icon: const Icon(Icons.notifications_active_outlined),
        onPressed: onReset,
      ),
    );
  }
}
