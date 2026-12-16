// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/chat_shortcuts_view.dart';
import 'package:fluffychat/person_chat/disappearing_timer.dart';
import 'package:fluffychat/person_chat/disappearing_timer_view.dart';
import 'package:fluffychat/utils/room_push_rule_state_extension.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'matrix.dart';

enum ChatPopupMenuActions {
  details,
  encryption,
  // Messenger: selbstlöschende Nachrichten (nur Bridges, die es können).
  disappearing,
  leave,
  search,
}

/// Messenger (Kürzel): ein Eintrag für den ganzen Chat der Person (gelesen,
/// archivieren, stumm, löschen …), mit seinem Tastenkürzel rechts.
class ChatMenuAction {
  final IconData icon;
  final String label;
  final String? shortcut;
  final VoidCallback onSelected;
  final bool destructive;

  const ChatMenuAction(
    this.icon,
    this.label,
    this.onSelected, {
    this.shortcut,
    this.destructive = false,
  });
}

class ChatSettingsPopupMenu extends StatefulWidget {
  final Room room;
  final bool displayChatDetails;

  /// Messenger: alle Chats der Person; selbstlöschende Nachrichten gelten für
  /// jeden, der sie kann. Ohne: nur [room].
  final List<Room>? personRooms;

  /// Messenger (Kürzel): Einträge für den ganzen Chat unter einem Strich,
  /// beim Öffnen des Menüs gebaut (Stand gelesen, Archiv, stumm).
  final List<ChatMenuAction> Function()? chatActions;

  /// Messenger: „Verlassen“ nur, wo [chatActions] kein „Chat löschen“ hat.
  final bool showLeave;

  const ChatSettingsPopupMenu(
    this.room,
    this.displayChatDetails, {
    this.personRooms,
    this.chatActions,
    this.showLeave = true,
    super.key,
  });

  @override
  ChatSettingsPopupMenuState createState() => ChatSettingsPopupMenuState();
}

class ChatSettingsPopupMenuState extends State<ChatSettingsPopupMenu> {
  StreamSubscription? notificationChangeSub;

  List<Room> get _timerRooms => [
    for (final r in widget.personRooms ?? [widget.room])
      if (editableDisappearingCapability(r) != null) r,
  ];

  @override
  void dispose() {
    notificationChangeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    notificationChangeSub ??= Matrix.of(context).client.onSync.stream
        .where((syncUpdate) => syncUpdate.hasPushRuleStateUpdate)
        .listen((u) => setState(() {}));
    return Stack(
      alignment: Alignment.center,
      children: [
        const SizedBox.shrink(),
        PopupMenuButton<Object>(
          useRootNavigator: true,
          onSelected: (choice) async {
            // Messenger (Kürzel): Einträge für den ganzen Chat.
            if (choice is ChatMenuAction) {
              choice.onSelected();
              return;
            }
            if (choice is! ChatPopupMenuActions) return;
            switch (choice) {
              case ChatPopupMenuActions.leave:
                final l10n = L10n.of(context);
                final router = GoRouter.of(context);
                final confirmed = await showOkCancelAlertDialog(
                  context: context,
                  title: l10n.areYouSure,
                  message: l10n.archiveRoomDescription,
                  okLabel: l10n.leave,
                  cancelLabel: l10n.cancel,
                  isDestructive: true,
                );
                if (confirmed != OkCancelResult.ok) return;
                if (!context.mounted) return;
                final result = await showFutureLoadingDialog(
                  context: context,
                  future: () => widget.room.leave(),
                );
                if (result.error == null) {
                  router.go('/rooms');
                }

                break;
              case ChatPopupMenuActions.details:
                _showChatDetails();
                break;
              case ChatPopupMenuActions.search:
                context.go('/rooms/${widget.room.id}/search');
                break;
              case ChatPopupMenuActions.encryption:
                context.go('/rooms/${widget.room.id}/encryption');
                break;
              case ChatPopupMenuActions.disappearing:
                await showDisappearingTimerDialog(context, _timerRooms);
                break;
            }
          },
          itemBuilder: (BuildContext context) => [
            if (widget.displayChatDetails && widget.room.membership == .join)
              PopupMenuItem<ChatPopupMenuActions>(
                value: ChatPopupMenuActions.details,
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).chatDetails),
                  ],
                ),
              ),
            if (widget.room.membership case .join || .leave)
              PopupMenuItem<ChatPopupMenuActions>(
                value: ChatPopupMenuActions.search,
                child: Row(
                  children: [
                    const Icon(Icons.search_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).search),
                  ],
                ),
              ),
            if (widget.room.membership case .join || .leave)
              PopupMenuItem<ChatPopupMenuActions>(
                value: ChatPopupMenuActions.encryption,
                child: Row(
                  children: [
                    const Icon(Icons.lock_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).encryption),
                  ],
                ),
              ),
            // Messenger: selbstlöschende Nachrichten, mit dem aktuellen Wert.
            if (_timerRooms.isNotEmpty)
              PopupMenuItem<ChatPopupMenuActions>(
                value: ChatPopupMenuActions.disappearing,
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(switch (commonDisappearingTimer([
                        for (final r in _timerRooms) disappearingTimerOf(r),
                      ])) {
                        null ||
                        Duration.zero => L10n.of(context).disappearingTitle,
                        final timer =>
                          L10n.of(context).chatMenuDisappearingWithTimer(
                            disappearingShortLabel(L10n.of(context), timer),
                          ),
                      }),
                    ),
                  ],
                ),
              ),
            if (widget.showLeave)
              PopupMenuItem<ChatPopupMenuActions>(
                value: ChatPopupMenuActions.leave,
                child: Row(
                  children: [
                    const Icon(Icons.delete_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).leave),
                  ],
                ),
              ),
            // Messenger (Kürzel): der ganze Chat, mit Tastenkürzeln.
            if (widget.chatActions?.call() case final actions?
                when actions.isNotEmpty) ...[
              const PopupMenuDivider(),
              for (final action in actions)
                PopupMenuItem<ChatMenuAction>(
                  value: action,
                  child: _chatActionRow(context, action),
                ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _chatActionRow(BuildContext context, ChatMenuAction action) {
    final color = action.destructive
        ? Theme.of(context).colorScheme.error
        : null;
    return Row(
      children: [
        Icon(action.icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Text(action.label, style: TextStyle(color: color)),
        ),
        if (action.shortcut case final shortcut?) ShortcutLabel(shortcut),
      ],
    );
  }

  void _showChatDetails() {
    if (GoRouterState.of(context).uri.path.endsWith('/details')) {
      context.go('/rooms/${widget.room.id}');
    } else {
      context.go('/rooms/${widget.room.id}/details');
    }
  }
}
