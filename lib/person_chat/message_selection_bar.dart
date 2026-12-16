import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'chat_shortcuts.dart';
import 'message_actions.dart';

/// Kopfleiste des Personen-Chats in der Mehrfachauswahl, die nur „Auswählen“
/// im Menü einer Nachricht startet (message_context_menu.dart): Anzahl,
/// Weiterleiten, Kopieren, Löschen und „Fertig“ (auch Esc). Aktionen für eine
/// einzelne Nachricht laufen über deren Menü, nicht über diese Leiste.
/// Kürzel: ⌘C kopieren, ⌫ oder ⌘⌫ löschen, ⇧⌘F weiterleiten (am Mac und
/// iPad mit ⌘, sonst Strg).
class MessageSelectionBar extends StatelessWidget
    implements PreferredSizeWidget {
  final List<Event> events;
  final String? myUserId;
  final Timeline? Function(String roomId) timelineOf;

  /// Auswahl beenden (Fertig, Esc, nach einer Aktion).
  final VoidCallback onDone;

  const MessageSelectionBar({
    required this.events,
    required this.myUserId,
    required this.timelineOf,
    required this.onDone,
    super.key,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final actions = SelectionActions.of(events, myUserId: myUserId);
    Future<void> forward() async {
      await forwardMessages(context, events, timelineOf);
      onDone();
    }

    Future<void> copy() async {
      await copyMessages(context, events, timelineOf);
      onDone();
    }

    Future<void> delete() async {
      if (await deleteMessages(context, events)) onDone();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): onDone,
        if (actions.copy) primaryActivator(LogicalKeyboardKey.keyC): copy,
        if (actions.delete) ...{
          const SingleActivator(LogicalKeyboardKey.backspace): delete,
          primaryActivator(LogicalKeyboardKey.backspace): delete,
        },
        if (actions.forward)
          primaryActivator(LogicalKeyboardKey.keyF, shift: true): forward,
      },
      child: Focus(
        autofocus: true,
        child: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: theme.colorScheme.secondaryContainer,
          foregroundColor: theme.colorScheme.onSecondaryContainer,
          title: Text(l10n.messageSelectionCount(events.length)),
          actions: [
            IconButton(
              icon: const Icon(Icons.forward_outlined),
              tooltip: l10n.forward,
              onPressed: actions.forward ? forward : null,
            ),
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: l10n.copy,
              onPressed: actions.copy ? copy : null,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: l10n.delete,
              onPressed: actions.delete ? delete : null,
            ),
            const SizedBox(width: 4),
            TextButton(
              onPressed: onDone,
              child: Text(l10n.messageSelectionDone),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
