import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat_list/chat_removal.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/read_marker_extension.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Das Archiv ist ein Raum-Tag: In der Chatliste fehlen archivierte Räume,
/// der Filter-Chip „Archiv“ (aus den u.-Tags) zeigt sie. Neue Nachrichten
/// holen einen Chat nicht zurück, wie bei WhatsApp mit der (seit 2021
/// voreingestellten) Einstellung „Chats archiviert lassen“.
const kArchiveTag = 'u.Archiv';

bool isArchived(Room room) => room.tags.containsKey(kArchiveTag);

/// Zählt der Raum für die Ungelesen-Abzeichen (Tab „Chats“, Seitenleiste,
/// Menü am App-Symbol)? Wie die Chatliste: ungelesen oder Einladung, aber
/// kein Space, kein Sticker-Raum und nichts aus dem Archiv. Stumme Chats
/// zählen wie bei WhatsApp nur mit einer Erwähnung oder als ungelesen
/// markiert: in verschlüsselten Räumen auf „nur Erwähnungen“ zählt der
/// Server wegen der Weck-Regel sonst jede Nachricht mit.
bool countsAsUnreadChat(Room room) {
  if (room.isSpace || isStickerRoom(room) || isArchived(room)) return false;
  if (room.membership == Membership.invite) return true;
  if (room.pushRuleState != PushRuleState.notify) {
    return room.highlightCount > 0 || room.markedUnread;
  }
  return room.isUnread;
}

/// Anzeigename eines eigenen Raum-Tags (`u.…`). Der Archiv-Tag heißt in den
/// Raumdaten immer `u.Archiv`, angezeigt wird er in der Sprache der App.
String roomTagLabel(L10n l10n, String tag) =>
    tag == kArchiveTag ? l10n.archive : tag.replaceFirst('u.', '');

/// Wischen auf einem Eintrag der Chatliste, für einen Raum oder alle Räume
/// einer Person: nach rechts gelesen/ungelesen, nach links Archiv und
/// Löschen.
class ChatSwipeActions extends StatelessWidget {
  final List<Room> rooms;

  /// Name im Löschen-Dialog (die Person); sonst der Name des Raums.
  final String? name;
  final Widget child;

  const ChatSwipeActions({
    super.key,
    required this.rooms,
    this.name,
    required this.child,
  });

  bool get _unread => rooms.any((room) => room.isUnreadOrInvited);

  bool get _archived => allArchived(rooms);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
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
            label: _unread ? l10n.chatListSwipeRead : l10n.unread,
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
            label: _archived ? l10n.chatListSwipeUnarchive : l10n.archive,
          ),
          SlidableAction(
            onPressed: (_) => _delete(context),
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
            icon: Icons.delete_outlined,
            label: l10n.delete,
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
          // Messenger (#3764): auch über versteckte Reaktionen hinweg.
          if (room.notificationCount > 0 && room.lastEvent != null) {
            await room.markAsRead();
          } else if (room.markedUnread) {
            await room.markUnread(false);
          }
        }
      },
    );
  }

  Future<void> _toggleArchive(BuildContext context) =>
      toggleArchive(context, rooms);

  Future<void> _delete(BuildContext context) =>
      deleteChats(context, rooms, name: name);
}
