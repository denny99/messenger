import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_list/compact_chat_list_tile.dart';
import 'package:fluffychat/person_chat/deleted_chats.dart';
import 'package:fluffychat/utils/date_time_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:fluffychat/utils/stale_last_events.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'mailbox_choice.dart';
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

  /// Messenger: Langes Drücken und Rechtsklick, das Kontextmenü der Chatliste
  /// (ChatListController.chatContextAction), wie bei ChatListItem an der
  /// Stelle des Fingers bzw. Mauszeigers.
  final void Function(BuildContext context, [Offset? globalPosition])?
  onLongPress;

  /// Messenger: kompakte Zeile (nur Bild, Name, Ungelesen) für die schmale
  /// Chatliste, siehe CompactChatListTile.
  final bool compact;

  const PersonChatListItem(
    this.chat, {
    required this.onTap,
    this.onLongPress,
    this.compact = false,
    this.activeChat = false,
    this.filter,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final onLongPress = this.onLongPress;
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

    if (compact) {
      final hasUnread = unread || chat.hasNewMessages;
      return CompactChatListTile(
        avatar: chat.person == null
            ? Avatar(
                mxContent: room.avatar,
                name: chat.name,
                size: CompactChatListTile.avatarSize,
              )
            : PersonAvatar(chat.person!, size: CompactChatListTile.avatarSize),
        name: chat.name,
        activeChat: activeChat,
        unread: hasUnread,
        muted: chat.isMuted,
        nameSuffix: (chat.person?.hasBirthdayToday() ?? false)
            ? Icon(
                Icons.cake_outlined,
                size: 16,
                color: theme.colorScheme.primary,
                semanticLabel: l10n.birthdayToday,
              )
            : null,
        unreadBadge: hasUnread
            ? _UnreadCount(
                count: notifications,
                highlight: chat.highlightCount > 0,
                strong: unread,
                muted: chat.isMuted,
              )
            : null,
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }

    var body = lastEvent?.calcLocalizedPlainText(
      MatrixLocals(l10n),
      hideReply: true,
      hideEdit: true,
      removeMarkdown: true,
    );
    // Messenger (Chat leeren): vom geleerten Verlauf keine Vorschau.
    if (lastEvent?.isCleared ?? false) {
      body = '';
    } else if (StaleLastEvents.isHiddenPreview(lastEvent)) {
      body = null;
    } else if (StaleLastEvents.isPlaceholder(lastEvent) ||
        // Messenger: nicht Entschlüsseltes wartet auf den Schlüssel oder wird
        // durch die Nachricht davor ersetzt (StaleLastEvents).
        StaleLastEvents.isUndecryptable(lastEvent)) {
      body = '…';
    } else if (body != null && lastEvent?.senderId == room.client.userID) {
      body = l10n.senderMessage(l10n.you, body);
    }
    if (body != null) body = withoutNetworkSuffix(body);

    final showUnread = unread || chat.hasNewMessages;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      // Die Auswahl blendet über, statt umzuspringen. Ohne Auswahl die
      // Farbe, die Material ohne eigene Farbe hätte.
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: backgroundColor ?? theme.canvasColor),
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        builder: (context, color, child) => Material(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
          clipBehavior: Clip.hardEdge,
          color: color,
          child: child,
        ),
        child: GestureDetector(
          onLongPressStart: onLongPress == null
              ? null
              : (details) {
                  HapticFeedback.heavyImpact();
                  onLongPress.call(context, details.globalPosition);
                },
          // Web context menu conflicts with native one
          onSecondaryTapDown: kIsWeb || onLongPress == null
              ? null
              : (details) => onLongPress.call(context, details.globalPosition),
          child: ListTile(
            minVerticalPadding: 16,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            onTap: onTap,
            // Messenger: Am Bild das Netz der neuesten Nachricht, rechts nur
            // die übrigen Netze der Person.
            leading: WithNetworkBadge(
              network: chat.badgeNetwork,
              borderColor: backgroundColor,
              child: chat.person == null
                  ? Avatar(mxContent: room.avatar, name: chat.name)
                  : PersonAvatar(chat.person!),
            ),
            title: Row(
              children: [
                // Messenger: Expanded statt Flexible + Spacer, sonst teilen
                // sich beide den freien Platz und die Zeit rückt bei kurzen
                // Namen nach links.
                Expanded(
                  child: Text(
                    chat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                  ),
                ),
                // Messenger (Geburtstag): Hinweis neben dem Namen.
                _RowReveal(
                  child: (chat.person?.hasBirthdayToday() ?? false)
                      ? const BirthdayHint()
                      : null,
                ),
                // Stumm und Angeheftet klappen weich auf und zu.
                _RowReveal(
                  child: chat.isMuted
                      ? const Icon(Icons.notifications_off_outlined, size: 16)
                      : null,
                ),
                _RowReveal(
                  child: chat.isFavourite
                      ? Icon(
                          Icons.push_pin,
                          size: 16,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                ),
                // Ohne Nachricht kein Datum (sonst „1. Jan. 0“).
                if (room.latestEventReceivedTime.year > 1970)
                  Padding(
                    padding: const EdgeInsets.only(left: 4.0),
                    child: MotionTextStyle(
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: chat.hasNewMessages
                            ? FontWeight.bold
                            : null,
                        color: chat.highlightCount > 0
                            ? theme.colorScheme.error
                            : chat.hasNewMessages
                            ? theme.colorScheme.primary
                            : null,
                      ),
                      child: Text(
                        room.latestEventReceivedTime.localizedTimeShort(
                          context,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Row(
              children: [
                // Eine neue Vorschau blendet über die alte.
                Expanded(
                  child: MotionSwitcher(
                    scale: 1,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      body ?? l10n.noMessagesYet,
                      key: ValueKey(
                        '${lastEvent?.eventId}_${lastEvent?.redacted}',
                      ),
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
                ),
                const SizedBox(width: 8),
                // Messenger: Netze als Stapel in der zweiten Zeile, damit der
                // Name die ganze erste Zeile hat; ohne das Netz am Bild.
                NetworkLogoStack(
                  networks: chat.otherNetworks,
                  faded: chat.pendingNetworks,
                  ringColor: backgroundColor ?? theme.colorScheme.surface,
                ),
                // Die Plakette für Ungelesenes klappt auf und zu.
                MotionReveal(
                  axis: Axis.horizontal,
                  alignment: Alignment.centerLeft,
                  child: showUnread
                      ? Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: _UnreadCount(
                            count: notifications,
                            highlight: chat.highlightCount > 0,
                            strong: unread,
                            // Stumm: die Zahl grau, wie bei WhatsApp.
                            muted: chat.isMuted,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ein kleines Ding neben dem Namen (Symbol, Hinweis), das mit Abstand
/// davor weich auf- und zuklappt.
class _RowReveal extends StatelessWidget {
  final Widget? child;

  const _RowReveal({required this.child});

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    return MotionReveal(
      axis: Axis.horizontal,
      alignment: Alignment.centerLeft,
      child: child == null
          ? null
          : Padding(padding: const EdgeInsets.only(left: 4.0), child: child),
    );
  }
}

/// Wie UnreadBubble, nur für die Summe über mehrere Räume.
class _UnreadCount extends StatelessWidget {
  final int count;
  final bool highlight;
  final bool strong;
  final bool muted;

  const _UnreadCount({
    required this.count,
    required this.highlight,
    required this.strong,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = count > 0 ? 20.0 : 14.0;
    final color = highlight
        ? theme.colorScheme.error
        : muted
        ? theme.colorScheme.surfaceContainerHighest
        : strong
        ? theme.colorScheme.primary
        : theme.colorScheme.primaryContainer;
    // Farbe, Größe und Zahl wechseln weich.
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      curve: Motion.curve,
      alignment: Alignment.center,
      height: size,
      constraints: BoxConstraints(minWidth: size),
      padding: EdgeInsets.symmetric(horizontal: count > 0 ? 6 : 0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size),
      ),
      child: MotionSwitcher(
        child: count > 0
            ? Text(
                '$count',
                key: ValueKey(count),
                style: TextStyle(
                  color: highlight
                      ? theme.colorScheme.onError
                      : muted
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              )
            : const SizedBox.shrink(key: ValueKey(0)),
      ),
    );
  }
}

/// Ein Raum der Person mit Logo, Netz und Raumname (bei Mail die Adresse
/// des Gegenübers); für die Menüs im Personen-Chat (Kanal, Chat-Details).
class PersonRoomTile extends StatelessWidget {
  final ContactChat chat;
  final void Function()? onTap;
  final bool selected;

  /// Statt des Netznamens, etwa „Chat-Details (WhatsApp)“.
  final String? title;

  /// Mit dem eigenen Postfach (siehe [mailboxNeeded]).
  final bool withMailbox;

  /// Räume, die diese Zeile zusammenfasst (siehe [channelGroups]); ihre
  /// ungelesenen Nachrichten zählen zusammen. Ohne: nur [chat].
  final List<ContactChat>? group;

  const PersonRoomTile(
    this.chat, {
    this.onTap,
    this.selected = false,
    this.title,
    this.withMailbox = false,
    this.group,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final room = chat.room;
    final rooms = [
      for (final c in group ?? [chat]) c.room,
    ];
    final count = rooms.fold(0, (sum, r) => sum + r.notificationCount);
    final highlight = rooms.any((r) => r.highlightCount > 0);
    return ListTile(
      leading: NetworkLogo(chat.network, size: 28),
      title: Text(title ?? chat.network.displayName(L10n.of(context))),
      // Messenger (Mail-Chat): die Adresse des Gegenübers.
      subtitle: Text(
        roomSubtitle(
          L10n.of(context),
          room,
          room.getDisplayNameWithoutBots(MatrixLocals(L10n.of(context))),
          withMailbox: withMailbox,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      selected: selected,
      trailing: count > 0
          ? _UnreadCount(count: count, highlight: highlight, strong: true)
          : selected
          ? const Icon(Icons.check)
          : null,
      onTap: onTap,
    );
  }
}
