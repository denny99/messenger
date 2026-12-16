import 'dart:async';

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_details/chat_details.dart';
import 'package:fluffychat/utils/matrix_live_kit_calls/matrix_live_kit_call.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/pulsating_widget.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'room_state.dart';

// Raum-Zustände im Personen-Chat (Einladung, Archiv, ersetzter oder
// verlassener Raum), Anruf-Knopf, Thread-Leiste und Details-Spalte; aus dem
// früheren Einzelchat (lib/pages/chat/chat.dart, chat_view.dart,
// chat_event_list.dart) übernommen.

/// Einladung annehmen (wie `joinChat` im Einzelchat). Der Index nimmt den
/// Raum danach auf, die Seite zeigt ihn dann wie jeden beigetretenen.
Future<void> acceptRoomInvite(BuildContext context, Room room) async {
  final result = await showFutureLoadingDialog(
    context: context,
    future: () => room.join(waitForSync: true),
  );
  if (!context.mounted || result.error != null) return;
  if (room.isSpace) context.go('/rooms?spaceId=${room.id}');
}

/// Einladung ablehnen, auf Wunsch auch den Einladenden blockieren (wie
/// `leaveChat` im Einzelchat).
Future<void> declineRoomInvite(BuildContext context, Room room) async {
  final l10n = L10n.of(context);
  final blockConsent = await showOkCancelAlertDialog(
    context: context,
    title: l10n.declineInvitation,
    message: l10n.doYouAlsoWantToBlock,
    cancelLabel: l10n.decline,
    okLabel: l10n.declineAndBlock,
    isDestructive: true,
  );
  if (blockConsent == null || !context.mounted) return;
  if (blockConsent == OkCancelResult.ok) {
    final inviteEvent = room.getState(
      EventTypes.RoomMember,
      room.client.userID!,
    );
    context.go(
      '/rooms/settings/security/ignorelist',
      extra: inviteEvent?.senderId,
    );
    return;
  }
  await leaveRoomAndClose(context, room);
}

/// Raum verlassen und zur Chatliste.
Future<void> leaveRoomAndClose(BuildContext context, Room room) async {
  final result = await showFutureLoadingDialog(
    context: context,
    future: room.leave,
  );
  if (!context.mounted || result.error != null) return;
  context.go('/rooms');
}

/// Verlassenen Einzelchat wieder öffnen: das Gegenüber neu einladen (wie
/// `recreateChat` im Einzelchat).
Future<void> reopenDirectChat(BuildContext context, Room room) async {
  final userId = room.directChatMatrixID;
  if (userId == null) return;
  await showFutureLoadingDialog(
    context: context,
    future: () => room.invite(userId),
  );
}

/// In den Raum wechseln, der [room] ersetzt (Tombstone), und den alten
/// verlassen (wie `goToNewRoomAction` im Einzelchat).
Future<void> enterReplacementRoom(BuildContext context, Room room) async {
  final result = await showFutureLoadingDialog(
    context: context,
    future: () async {
      final users = await room.requestParticipants(
        [Membership.join, Membership.leave],
        true,
        false,
      );
      users.sort((a, b) => a.powerLevel.level.compareTo(b.powerLevel.level));
      final via = users
          .map((user) => user.id.domain)
          .whereType<String>()
          .toSet()
          .take(10)
          .toList();
      return room.client.joinRoom(
        room
            .getState(EventTypes.RoomTombstone)!
            .parsedTombstoneContent
            .replacementRoom,
        via: via,
      );
    },
  );
  if (!context.mounted || result.error != null) return;
  context.go('/rooms/${result.result!}');
  await showFutureLoadingDialog(context: context, future: room.leave);
}

/// `?action=call` (aus Anruf-Benachrichtigungen): den Anruf im Raum starten
/// oder ihm beitreten, wie der Einzelchat beim Öffnen.
void startCallForAction(BuildContext context, String? action, String? roomId) {
  if (action != 'call' || roomId == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    Matrix.of(context).activeCallRoomId.value = roomId;
  });
}

/// Leiste statt oder über dem Eingabefeld für [banner] (nie
/// [RoomStateBanner.none]).
class RoomStateBar extends StatelessWidget {
  final Room room;
  final RoomStateBanner banner;

  const RoomStateBar({required this.room, required this.banner, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final errorStyle = TextButton.styleFrom(
      padding: const EdgeInsets.all(16),
      foregroundColor: theme.colorScheme.error,
    );
    final style = TextButton.styleFrom(padding: const EdgeInsets.all(16));
    final content = switch (banner) {
      RoomStateBanner.none => const SizedBox.shrink(),
      RoomStateBanner.invite => Row(
        children: [
          Expanded(
            child: TextButton.icon(
              style: errorStyle,
              icon: const Icon(Icons.cancel_outlined),
              onPressed: () => declineRoomInvite(context, room),
              label: Text(l10n.decline),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              style: style,
              icon: const Icon(Icons.check_outlined),
              onPressed: () => acceptRoomInvite(context, room),
              label: Text(l10n.accept),
            ),
          ),
        ],
      ),
      RoomStateBanner.archived => ListTile(
        leading: const Icon(Icons.archive_outlined),
        title: Text(l10n.personChatArchivedBanner),
        subtitle: Text(l10n.personChatArchivedBannerHint),
      ),
      RoomStateBanner.upgraded => Padding(
        padding: const EdgeInsets.all(8),
        child: ElevatedButton.icon(
          icon: const Icon(Icons.chevron_right),
          label: Text(l10n.enterNewChat),
          onPressed: () => enterReplacementRoom(context, room),
        ),
      ),
      RoomStateBanner.abandonedDm => Row(
        children: [
          Expanded(
            child: TextButton.icon(
              style: errorStyle,
              icon: const Icon(Icons.archive_outlined),
              onPressed: () => leaveRoomAndClose(context, room),
              label: Text(l10n.leave),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              style: style,
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => reopenDirectChat(context, room),
              label: Text(l10n.reopenChat),
            ),
          ),
        ],
      ),
    };
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FluffyThemes.maxTimelineWidth,
            ),
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              clipBehavior: Clip.hardEdge,
              // Messenger (Bewegung): wechselt der Zustand (etwa nach dem
              // Annehmen), blendet der Inhalt über und die Höhe folgt.
              child: AnimatedSize(
                duration: Motion.of(context, Motion.medium),
                curve: Motion.curve,
                alignment: Alignment.bottomCenter,
                child: MotionSwitcher(
                  scale: 1,
                  child: KeyedSubtree(key: ValueKey(banner), child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Statt des Verlaufs bei einer Einladung: Raumbild und wer eingeladen hat
/// (wie chat_event_list.dart im Einzelchat).
class RoomInviteCard extends StatelessWidget {
  final Room room;

  const RoomInviteCard(this.room, {super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final inviteState = room.unsafeGetUserFromMemoryOrFallback(
      room.client.userID!,
    );
    final sender = room
        .unsafeGetUserFromMemoryOrFallback(inviteState.senderId)
        .calcDisplayname();
    final nameOrAlias = room.name.isNotEmpty
        ? room.name
        : room.canonicalAlias.isNotEmpty
        ? room.canonicalAlias
        : null;
    return Center(
      child: Container(
        padding: const EdgeInsets.all(32),
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 16,
          children: [
            Avatar(
              mxContent: room.avatar,
              name: room.getDisplayNameWithoutBots(MatrixLocals(l10n)),
              size: Avatar.defaultSize * 2.5,
            ),
            Text(
              nameOrAlias == null
                  ? l10n.youInvitedBy(sender)
                  : room.isSpace
                  ? l10n.senderHasInvitedYouToTheSpace(sender, nameOrAlias)
                  : l10n.senderHasInvitedYouToTheChat(sender, nameOrAlias),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Anruf-Knopf (MatrixRTC/LiveKit) für [room]: pulsierend mit Teilnehmerzahl,
/// solange ein Anruf läuft, sonst ein Hörer, wenn der Server LiveKit kann.
class RoomCallButton extends StatefulWidget {
  final Room room;

  const RoomCallButton(this.room, {super.key});

  @override
  State<RoomCallButton> createState() => _RoomCallButtonState();
}

class _RoomCallButtonState extends State<RoomCallButton> {
  /// Ob der Server LiveKit-Anrufe kann, je Client nur einmal gefragt.
  static final _support = Expando<Future<bool>>();

  bool _supported = false;
  StreamSubscription<SyncUpdate>? _sub;

  @override
  void initState() {
    super.initState();
    final client = widget.room.client;
    final support = _support[client] ??= client
        .getLiveKitServiceUrls()
        .then((urls) => urls.isNotEmpty)
        .catchError((Object e) {
          Logs().d('LiveKit-Anrufe nicht prüfbar', e);
          return false;
        });
    support.then((value) {
      if (mounted && value != _supported) setState(() => _supported = value);
    });
    // Anrufer kommen als Zustandsereignisse: bei jedem Update des Raums neu
    // zeichnen.
    _sub = client.onSync.stream
        .where((s) => s.rooms?.join?.containsKey(widget.room.id) ?? false)
        .listen((_) {
          if (mounted) setState(() {});
        });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _start() => Matrix.of(context).activeCallRoomId.value = widget.room.id;

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final theme = Theme.of(context);
    if (room.hasActiveMatrixRtcCall) {
      return PulsatingWidget(
        color: theme.colorScheme.error,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: TextButton.icon(
            icon: Icon(switch (room.activeMatrixRtcCallIntent) {
              MatrixRtcCallIntent.voice => Icons.video_call_outlined,
              _ => Icons.mic_outlined,
            }),
            label: Text(room.getActiveMatrixRtcMembers().length.toString()),
            onPressed: room.hasPermissionForMatrixRtcCall ? _start : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
          ),
        ),
      );
    }
    if (!_supported || !room.hasPermissionForMatrixRtcCall) {
      return const SizedBox.shrink();
    }
    return IconButton(
      icon: const Icon(Icons.call_outlined),
      tooltip: L10n.of(context).personChatMatrixCall,
      onPressed: _start,
    );
  }
}

/// Leiste über einem offenen Thread mit Zurück in den ganzen Chat.
class PersonChatThreadBar extends StatelessWidget {
  final VoidCallback onClose;

  const PersonChatThreadBar({required this.onClose, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: ListTile(
        dense: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: L10n.of(context).personChatBackToChat,
          color: theme.colorScheme.onSecondaryContainer,
          onPressed: onClose,
        ),
        title: Text(
          L10n.of(context).thread,
          style: TextStyle(color: theme.colorScheme.onSecondaryContainer),
        ),
        subtitle: Text(
          L10n.of(context).personChatThreadHint,
          style: TextStyle(color: theme.colorScheme.onSecondaryContainer),
        ),
      ),
    );
  }
}

/// Dritte Spalte auf breiten Bildschirmen: die Details von [room] neben dem
/// Verlauf (wie im Einzelchat, Einstellung `displayChatDetailsColumn`).
class RoomDetailsColumn extends StatelessWidget {
  final Room room;
  final VoidCallback onClose;

  const RoomDetailsColumn({
    required this.room,
    required this.onClose,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: FluffyThemes.columnWidth,
    clipBehavior: Clip.hardEdge,
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(width: 1, color: Theme.of(context).dividerColor),
      ),
    ),
    child: ChatDetails(
      key: ValueKey(room.id),
      roomId: room.id,
      embeddedCloseButton: IconButton(
        icon: const Icon(Icons.close),
        onPressed: onClose,
      ),
    ),
  );
}
