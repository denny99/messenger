import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'message_actions.dart';

/// Kopfleiste des Personen-Chats in der Mehrfachauswahl, die nur „Auswählen“
/// im Menü einer Nachricht startet (message_context_menu.dart): Anzahl,
/// Weiterleiten, Kopieren, Löschen und „Fertig“ (auch Esc). Aktionen für eine
/// einzelne Nachricht laufen über deren Menü, nicht über diese Leiste.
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
    final actions = SelectionActions.of(events, myUserId: myUserId);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onDone},
      child: Focus(
        autofocus: true,
        child: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: theme.colorScheme.secondaryContainer,
          foregroundColor: theme.colorScheme.onSecondaryContainer,
          title: Text('${events.length} ausgewählt'),
          actions: [
            IconButton(
              icon: const Icon(Icons.forward_outlined),
              tooltip: 'Weiterleiten',
              onPressed: actions.forward
                  ? () async {
                      await forwardMessages(context, events, timelineOf);
                      onDone();
                    }
                  : null,
            ),
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: 'Kopieren',
              onPressed: actions.copy
                  ? () async {
                      await copyMessages(context, events, timelineOf);
                      onDone();
                    }
                  : null,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Löschen',
              onPressed: actions.delete
                  ? () async {
                      if (await deleteMessages(context, events)) onDone();
                    }
                  : null,
            ),
            const SizedBox(width: 4),
            TextButton(onPressed: onDone, child: const Text('Fertig')),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
