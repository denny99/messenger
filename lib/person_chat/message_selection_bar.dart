import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/event_info_dialog.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'message_actions.dart';

enum _MoreAction { pin, save, info, report }

/// Kopfleiste des Personen-Chats, solange Nachrichten ausgewählt sind: Anzahl
/// und die Aktionen, die für die ganze Auswahl gehen ([SelectionActions]),
/// wie FluffyChats Kopf im Auswahlmodus (lib/pages/chat/chat_view.dart) samt
/// Weiterleiten und Erneut-Senden aus dessen Eingabezeile.
///
/// Antworten und Bearbeiten ändern das Eingabefeld und gehen deshalb über
/// [onReply] und [onEdit] an die Seite; alles andere erledigt die Leiste und
/// ruft danach [onDone] (Auswahl leeren).
class MessageSelectionBar extends StatelessWidget
    implements PreferredSizeWidget {
  final List<Event> events;
  final String? myUserId;
  final Timeline? Function(String roomId) timelineOf;
  final VoidCallback onDone;
  final void Function(Event event) onReply;
  final void Function(Event event) onEdit;

  /// Messenger (Raum): „Im Thread antworten“; null blendet es aus (etwa im
  /// offenen Thread).
  final void Function(Event event)? onReplyInThread;

  const MessageSelectionBar({
    required this.events,
    required this.myUserId,
    required this.timelineOf,
    required this.onDone,
    required this.onReply,
    required this.onEdit,
    this.onReplyInThread,
    super.key,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  Future<void> _more(BuildContext context, _MoreAction action) async {
    final event = events.single;
    switch (action) {
      case _MoreAction.pin:
        await togglePinMessage(context, event);
        onDone();
      case _MoreAction.save:
        await event.saveFile(context);
        onDone();
      case _MoreAction.info:
        event.showInfoDialog(context);
        onDone();
      case _MoreAction.report:
        if (await reportMessage(context, event)) onDone();
    }
  }

  PopupMenuItem<_MoreAction> _item(
    _MoreAction value,
    IconData icon,
    String label, {
    Color? color,
  }) => PopupMenuItem(
    value: value,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Text(label),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final actions = SelectionActions.of(events, myUserId: myUserId);
    final single = events.length == 1 ? events.single : null;
    final hasMore =
        actions.pin || actions.save || actions.info || actions.report;
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: theme.colorScheme.tertiaryContainer,
      foregroundColor: theme.colorScheme.onTertiaryContainer,
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.close,
        onPressed: onDone,
      ),
      title: Text('${events.length}'),
      actions: [
        if (actions.sendAgain)
          IconButton(
            icon: const Icon(Icons.send_outlined),
            tooltip: l10n.tryToSendAgain,
            onPressed: () {
              sendMessageAgain(single!, timelineOf(single.room.id));
              onDone();
            },
          ),
        if (actions.reply)
          IconButton(
            icon: const Icon(Icons.reply_outlined),
            tooltip: 'Antworten',
            onPressed: () => onReply(single!),
          ),
        if (actions.reply &&
            onReplyInThread != null &&
            single!.relationshipType != RelationshipTypes.thread)
          IconButton(
            icon: const Icon(Icons.message_outlined),
            tooltip: 'Im Thread antworten',
            onPressed: () => onReplyInThread!(single),
          ),
        if (actions.edit)
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Bearbeiten',
            onPressed: () => onEdit(single!),
          ),
        if (actions.copy)
          IconButton(
            icon: const Icon(Icons.copy_outlined),
            tooltip: 'Kopieren',
            onPressed: () async {
              await copyMessages(context, events, timelineOf);
              onDone();
            },
          ),
        if (actions.forward)
          IconButton(
            icon: const Icon(Icons.forward_outlined),
            tooltip: 'Weiterleiten',
            onPressed: () async {
              await forwardMessages(context, events, timelineOf);
              onDone();
            },
          ),
        if (actions.delete)
          IconButton(
            icon: const Icon(Icons.delete_outlined),
            tooltip: 'Löschen',
            onPressed: () async {
              if (await deleteMessages(context, events)) onDone();
            },
          ),
        if (hasMore)
          PopupMenuButton<_MoreAction>(
            useRootNavigator: true,
            onSelected: (action) => _more(context, action),
            itemBuilder: (context) => [
              if (actions.pin)
                actions.pinned
                    ? _item(_MoreAction.pin, Icons.push_pin, l10n.unpin)
                    : _item(
                        _MoreAction.pin,
                        Icons.push_pin_outlined,
                        l10n.pinMessage,
                      ),
              if (actions.save)
                _item(
                  _MoreAction.save,
                  Icons.download_outlined,
                  l10n.downloadFile,
                ),
              if (actions.info)
                _item(_MoreAction.info, Icons.info_outlined, l10n.messageInfo),
              if (actions.report)
                _item(
                  _MoreAction.report,
                  Icons.shield_outlined,
                  l10n.reportMessage,
                  color: Colors.red,
                ),
            ],
          ),
      ],
    );
  }
}
