import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/date_time_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/stale_last_events.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'person_chats.dart';

/// Eintrag der Chatliste für eine zusammengeführte Person: ein Eintrag statt
/// einem je Netz. Name und Bild aus den Kontakten, die Logos aller Netze, die
/// Vorschau aus dem Raum mit der neuesten Nachricht und die ungelesenen
/// Nachrichten aller Räume zusammen.
///
/// Ein eigenes Widget statt Änderungen an ChatListItem, damit der Upstream-Code
/// unangetastet bleibt; Aufbau und Abstände folgen ihm.
class PersonChatListItem extends StatelessWidget {
  final PersonChat chat;
  final bool activeChat;
  final String? filter;
  final void Function() onTap;

  const PersonChatListItem(
    this.chat, {
    required this.onTap,
    this.activeChat = false,
    this.filter,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final filter = this.filter;
    if (filter != null && filter.isNotEmpty && !chat.matches(filter)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final newest = chat.previewChat;
    final room = newest.room;
    final lastEvent = room.lastEvent;
    final notifications = chat.notificationCount;
    final unread = notifications > 0 || chat.markedUnread;
    final backgroundColor = activeChat
        ? theme.colorScheme.secondaryContainer
        : null;

    var body = lastEvent?.calcLocalizedBody(
      MatrixLocals(l10n),
      hideReply: true,
      hideEdit: true,
      plaintextBody: true,
      removeMarkdown: true,
    );
    if (StaleLastEvents.isPlaceholder(lastEvent)) {
      body = '…';
    } else if (body != null && lastEvent?.senderId == room.client.userID) {
      body = l10n.senderMessage(l10n.you, body);
    }
    if (body != null) body = withoutNetworkSuffix(body);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        clipBehavior: Clip.hardEdge,
        color: backgroundColor,
        child: GestureDetector(
          onSecondaryTap: () => showPersonRoomsSheet(context, chat),
          child: ListTile(
            minVerticalPadding: 16,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            onTap: onTap,
            onLongPress: () => showPersonRoomsSheet(context, chat),
            leading: WithNetworkBadge(
              network: lastEvent == null ? null : newest.network,
              borderColor: backgroundColor,
              child: PersonAvatar(chat.person),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    chat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                  ),
                ),
                const SizedBox(width: 6),
                for (final network in chat.networks)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: NetworkLogo(network, size: 16),
                  ),
                for (final network in chat.pendingNetworks)
                  Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Opacity(
                      opacity: 0.45,
                      child: NetworkLogo(network, size: 16),
                    ),
                  ),
                const Spacer(),
                if (chat.isMuted)
                  const Padding(
                    padding: EdgeInsets.only(left: 4.0),
                    child: Icon(Icons.notifications_off_outlined, size: 16),
                  ),
                if (chat.isFavourite)
                  Padding(
                    padding: const EdgeInsets.only(left: 4.0),
                    child: Icon(
                      Icons.push_pin,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 4.0),
                  child: Text(
                    room.latestEventReceivedTime.localizedTimeShort(context),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: chat.hasNewMessages ? FontWeight.bold : null,
                      color: chat.highlightCount > 0
                          ? theme.colorScheme.error
                          : chat.hasNewMessages
                          ? theme.colorScheme.primary
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Row(
              children: [
                Expanded(
                  child: Text(
                    body ?? l10n.noMessagesYet,
                    softWrap: false,
                    maxLines: notifications > 0 ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      decoration: lastEvent?.redacted == true
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (unread || chat.hasNewMessages)
                  _UnreadCount(
                    count: notifications,
                    highlight: chat.highlightCount > 0,
                    strong: unread,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wie UnreadBubble, nur für die Summe über mehrere Räume.
class _UnreadCount extends StatelessWidget {
  final int count;
  final bool highlight;
  final bool strong;

  const _UnreadCount({
    required this.count,
    required this.highlight,
    required this.strong,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = count > 0 ? 20.0 : 14.0;
    final color = highlight
        ? theme.colorScheme.error
        : strong
        ? theme.colorScheme.primary
        : theme.colorScheme.primaryContainer;
    return Container(
      alignment: Alignment.center,
      height: size,
      constraints: BoxConstraints(minWidth: size),
      padding: EdgeInsets.symmetric(horizontal: count > 0 ? 6 : 0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size),
      ),
      child: count > 0
          ? Text(
              '$count',
              style: TextStyle(
                color: highlight
                    ? theme.colorScheme.onError
                    : theme.colorScheme.onPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            )
          : null,
    );
  }
}

/// Ein Raum der Person mit Logo, Netz und Raumname; für das Blatt
/// „Einzelchats anzeigen“ und das Menü im Personen-Chat.
class PersonRoomTile extends StatelessWidget {
  final ContactChat chat;
  final void Function()? onTap;
  final bool selected;

  const PersonRoomTile(
    this.chat, {
    this.onTap,
    this.selected = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final room = chat.room;
    final count = room.notificationCount;
    return ListTile(
      leading: NetworkLogo(chat.network, size: 28),
      title: Text(chat.network.label),
      subtitle: Text(
        room.getDisplayNameWithoutBots(MatrixLocals(L10n.of(context))),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      selected: selected,
      trailing: count > 0
          ? _UnreadCount(
              count: count,
              highlight: room.highlightCount > 0,
              strong: true,
            )
          : selected
          ? const Icon(Icons.check)
          : null,
      onTap: onTap,
    );
  }
}

/// „Einzelchats anzeigen“: die Räume der Person, um einen einzeln zu öffnen.
Future<void> showPersonRoomsSheet(BuildContext context, PersonChat chat) =>
    showAdaptiveBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: PersonAvatar(chat.person),
                title: Text(
                  chat.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Einzelchats anzeigen'),
                trailing: CloseButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ),
              const Divider(height: 1),
              for (final c in chat.chats)
                PersonRoomTile(
                  c,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.go('/rooms/${c.room.id}');
                  },
                ),
            ],
          ),
        ),
      ),
    );
