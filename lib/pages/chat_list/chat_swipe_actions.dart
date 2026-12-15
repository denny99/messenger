import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Das Archiv ist ein Raum-Tag: In der Chatliste fehlen archivierte Räume,
/// der Filter-Chip „Archiv“ (aus den u.-Tags) zeigt sie. Neue Nachrichten
/// holen einen Chat nicht zurück, wie bei WhatsApp.
const kArchiveTag = 'u.Archiv';

bool isArchived(Room room) => room.tags.containsKey(kArchiveTag);

/// Wischen auf einem Eintrag der Chatliste, für einen Raum oder alle Räume
/// einer Person: nach rechts gelesen/ungelesen, nach links Archiv und
/// Löschen.
class ChatSwipeActions extends StatelessWidget {
  final List<Room> rooms;
  final Widget child;

  const ChatSwipeActions({super.key, required this.rooms, required this.child});

  bool get _unread => rooms.any((room) => room.isUnreadOrInvited);

  bool get _archived => rooms.isNotEmpty && rooms.every(isArchived);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final joined = rooms.where((r) => r.membership == Membership.join);
    if (joined.isEmpty) return child;
    return Slidable(
      groupTag: 'chat_list',
      startActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.25,
        children: [
          SlidableAction(
            onPressed: (_) => _toggleRead(context),
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
            icon: _unread
                ? Icons.mark_chat_read_outlined
                : Icons.mark_chat_unread_outlined,
            label: _unread ? 'Gelesen' : 'Ungelesen',
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.5,
        children: [
          SlidableAction(
            onPressed: (_) => _toggleArchive(context),
            backgroundColor: theme.colorScheme.secondaryContainer,
            foregroundColor: theme.colorScheme.onSecondaryContainer,
            icon: _archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            label: _archived ? 'Zurück' : 'Archiv',
          ),
          SlidableAction(
            onPressed: (_) => _delete(context),
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            icon: Icons.delete_outlined,
            label: 'Löschen',
          ),
        ],
      ),
      child: child,
    );
  }

  Iterable<Room> get _joined =>
      rooms.where((r) => r.membership == Membership.join);

  Future<void> _toggleRead(BuildContext context) async {
    final markRead = _unread;
    final rooms = _joined.toList();
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        if (!markRead) {
          // Ungelesen markieren reicht an einem Raum: dem mit der neuesten
          // Nachricht.
          rooms.sort(
            (a, b) =>
                b.latestEventReceivedTime.compareTo(a.latestEventReceivedTime),
          );
          await rooms.first.markUnread(true);
          return;
        }
        for (final room in rooms) {
          if (room.markedUnread) await room.markUnread(false);
          final last = room.lastEvent;
          if (room.notificationCount > 0 && last != null) {
            await room.setReadMarker(last.eventId, mRead: last.eventId);
          }
        }
      },
    );
  }

  Future<void> _toggleArchive(BuildContext context) async {
    final archive = !_archived;
    final rooms = _joined.toList();
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        for (final room in rooms) {
          if (archive && !isArchived(room)) {
            await room.addTag(kArchiveTag);
          } else if (!archive && isArchived(room)) {
            await room.removeTag(kArchiveTag);
          }
        }
      },
    );
  }

  Future<void> _delete(BuildContext context) async {
    final rooms = _joined.toList();
    final confirmed = await showOkCancelAlertDialog(
      context: context,
      title: rooms.length == 1
          ? 'Chat löschen?'
          : 'Alle ${rooms.length} Chats löschen?',
      // Messenger: Verlässt man einen Mail-Chat, legt die Mail-Bridge alle
      // Mails dieses Chats im Postfach in den Papierkorb (auch gesendete).
      message: rooms.any(isEmailConversation)
          ? 'Der Chat verschwindet aus der Liste. Alle Mails des Chats, auch '
                'deine gesendeten, wandern im Postfach in den Papierkorb. Kommt '
                'eine neue Nachricht, legt die Bridge den Chat neu an.'
          : 'Der Chat verschwindet aus der Liste. Kommt eine neue Nachricht, '
                'legt die Bridge ihn neu an.',
      okLabel: 'Löschen',
      cancelLabel: 'Abbrechen',
      isDestructive: true,
    );
    if (confirmed != OkCancelResult.ok || !context.mounted) return;
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        for (final room in rooms) {
          await room.leave();
        }
      },
    );
  }
}
