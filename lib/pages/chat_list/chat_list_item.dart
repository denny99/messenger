// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_list/active_call_indicator.dart';
import 'package:fluffychat/pages/chat_list/compact_chat_list_tile.dart';
import 'package:fluffychat/pages/chat_list/unread_bubble.dart';
import 'package:fluffychat/person_chat/deleted_chats.dart';
import 'package:fluffychat/utils/matrix_live_kit_calls/matrix_live_kit_call.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:fluffychat/utils/room_push_rule_state_extension.dart';
import 'package:fluffychat/utils/room_status_extension.dart';
import 'package:fluffychat/utils/stale_last_events.dart';
import 'package:fluffychat/widgets/hover_builder.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/typing_animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../config/themes.dart';
import '../../utils/date_time_extension.dart';
import '../../widgets/avatar.dart';

class ChatListItem extends StatelessWidget {
  final Room room;
  final Room? space;
  final bool activeChat;
  final void Function(BuildContext context, [Offset? globalPosition])?
  onLongPress;
  final void Function()? onForget;
  final void Function() onTap;
  final String? filter;

  /// Messenger: kompakte Zeile (nur Bild, Name, Ungelesen) für die schmale
  /// Chatliste, siehe CompactChatListTile.
  final bool compact;

  const ChatListItem(
    this.room, {
    this.activeChat = false,
    this.compact = false,
    required this.onTap,
    this.onLongPress,
    this.onForget,
    this.filter,
    this.space,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final isMuted = room.effectivePushRuleState != PushRuleState.notify;
    final typingText = room.getLocalizedTypingText(context);
    final lastEvent = room.lastEvent;
    final ownMessage = lastEvent?.senderId == room.client.userID;
    final directChatMatrixId = room.directChatMatrixID;
    final isDirectChat = directChatMatrixId != null;
    final hasNotifications = room.notificationCount > 0;
    final backgroundColor = activeChat
        ? theme.colorScheme.secondaryContainer
        : null;
    final displayname = room.getDisplayNameWithoutBots(
      MatrixLocals(L10n.of(context)),
    );
    final filter = this.filter;
    if (filter != null && !displayname.toLowerCase().contains(filter)) {
      return const SizedBox.shrink();
    }

    if (compact) {
      final hasUnread = room.isUnreadOrInvited || room.hasNewMessages;
      return FutureBuilder(
        future: room.name.isEmpty ? room.loadHeroUsers() : null,
        builder: (context, _) => CompactChatListTile(
          avatar: Avatar(
            mxContent: room.avatar,
            name: displayname,
            size: CompactChatListTile.avatarSize,
            borderRadius: room.isSpace
                ? BorderRadius.circular(AppConfig.spaceBorderRadius)
                : null,
          ),
          name: displayname,
          activeChat: activeChat,
          unread: hasUnread,
          muted: isMuted,
          unreadBadge: hasUnread ? UnreadBubble(room: room) : null,
          onTap: onTap,
          onLongPress: this.onLongPress,
        ),
      );
    }

    final needLastEventSender =
        lastEvent != null &&
        room.getState(EventTypes.RoomMember, lastEvent.senderId) == null;
    final space = this.space;
    final onLongPress = this.onLongPress;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      // Messenger: die Auswahl blendet über, statt umzuspringen; ohne
      // Auswahl die Farbe, die Material ohne eigene Farbe hätte.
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
        child: FutureBuilder(
          future: room.name.isEmpty ? room.loadHeroUsers() : null,
          builder: (context, _) => HoverBuilder(
            builder: (context, hovered) => GestureDetector(
              onLongPressStart: onLongPress == null
                  ? null
                  : (details) {
                      HapticFeedback.heavyImpact();
                      onLongPress.call(context, details.globalPosition);
                    },
              // Web context menu conflicts with native one
              onSecondaryTapDown: kIsWeb || onLongPress == null
                  ? null
                  : (details) =>
                        onLongPress.call(context, details.globalPosition),
              child: ListTile(
                minVerticalPadding: 16,
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: SizedBox(
                  width: Avatar.defaultSize,
                  height: Avatar.defaultSize,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (space != null)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Builder(
                            builder: (context) => Avatar(
                              shapeBorder: RoundedSuperellipseBorder(
                                side: BorderSide(
                                  width: 2,
                                  color:
                                      backgroundColor ??
                                      theme.colorScheme.surface,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppConfig.spaceBorderRadius * 0.75,
                                ),
                              ),
                              borderRadius: BorderRadius.circular(
                                AppConfig.spaceBorderRadius * 0.75,
                              ),
                              mxContent: space.avatar,
                              size: Avatar.defaultSize * 0.75,
                              name: space.getDisplayNameWithoutBots(),
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Avatar(
                          shapeBorder: space == null
                              ? room.isSpace
                                    ? RoundedSuperellipseBorder(
                                        side: BorderSide(
                                          width: 1,
                                          color: theme.dividerColor,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          AppConfig.spaceBorderRadius,
                                        ),
                                      )
                                    : null
                              : RoundedRectangleBorder(
                                  side: BorderSide(
                                    width: 2,
                                    color:
                                        backgroundColor ??
                                        theme.colorScheme.surface,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    Avatar.defaultSize,
                                  ),
                                ),
                          borderRadius: room.isSpace
                              ? BorderRadius.circular(
                                  AppConfig.spaceBorderRadius,
                                )
                              : null,
                          mxContent: room.avatar,
                          size: space != null
                              ? Avatar.defaultSize * 0.75
                              : Avatar.defaultSize,
                          name: displayname,
                          presenceUserId: directChatMatrixId,
                          presenceBackgroundColor: backgroundColor,
                        ),
                      ),
                      // Messenger: Netz der letzten Nachricht unten links.
                      if (space == null && room.lastEvent != null)
                        if (roomNetwork(room) case final network?)
                          Positioned(
                            left: -3,
                            bottom: -3,
                            child: NetworkBadge(
                              network,
                              borderColor: backgroundColor,
                            ),
                          ),
                    ],
                  ),
                ),
                title: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        displayname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      ),
                    ),
                    // Messenger: Stumm, Unwichtig und Angeheftet klappen
                    // weich auf und zu.
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: isMuted
                          ? const Padding(
                              padding: EdgeInsets.only(left: 4.0),
                              child: Icon(
                                Icons.notifications_off_outlined,
                                size: 16,
                              ),
                            )
                          : null,
                    ),
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: room.isLowPriority
                          ? Padding(
                              padding: EdgeInsets.only(
                                right: hasNotifications ? 4.0 : 0.0,
                              ),
                              child: Icon(
                                Icons.low_priority,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                            )
                          : null,
                    ),
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: room.isFavourite
                          ? Padding(
                              padding: EdgeInsets.only(
                                right: hasNotifications ? 4.0 : 0.0,
                              ),
                              child: Icon(
                                Icons.push_pin,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                            )
                          : null,
                    ),
                    // Messenger: ohne Nachricht kein Datum (sonst „1. Jan. 0“).
                    if (!room.isSpace &&
                        room.membership != Membership.invite &&
                        room.latestEventReceivedTime.year > 1970)
                      Padding(
                        padding: const EdgeInsets.only(left: 4.0),
                        // Messenger: fett und farbig bei Neuem blendet über.
                        child: MotionTextStyle(
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: room.hasNewMessages
                                ? FontWeight.bold
                                : null,
                            color: room.highlightCount >= 1
                                ? theme.colorScheme.error
                                : room.hasNewMessages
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
                    // Messenger: Anruf und Senden klappen weich auf und zu.
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: room.hasActiveMatrixRtcCall
                          ? Padding(
                              padding: const EdgeInsets.only(right: 4.0),
                              child: ActiveCallIndicator(room: room),
                            )
                          : null,
                    ),
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child:
                          typingText.isEmpty &&
                              ownMessage &&
                              room.lastEvent?.status.isSending == true
                          ? const Padding(
                              padding: EdgeInsets.only(right: 4.0),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator.adaptive(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : null,
                    ),
                    AnimatedSize(
                      clipBehavior: Clip.hardEdge,
                      duration: FluffyThemes.animationDuration,
                      curve: FluffyThemes.animationCurve,
                      child: typingText.isNotEmpty
                          ? Padding(
                              padding: const EdgeInsets.only(right: 4.0),
                              child: TypingAnimation(size: 4.0),
                            )
                          : room.lastEvent?.relationshipType ==
                                RelationshipTypes.thread
                          ? Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outline,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppConfig.borderRadius,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8.0,
                              ),
                              margin: const EdgeInsets.only(right: 4.0),
                              child: Row(
                                mainAxisSize: .min,
                                children: [
                                  Icon(
                                    Icons.message_outlined,
                                    size: 12,
                                    color: theme.colorScheme.outline,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    L10n.of(context).thread,
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    // Messenger: neue Vorschau, Tippen und Nachricht
                    // blenden übereinander.
                    Expanded(
                      child: MotionSwitcher(
                        scale: 1,
                        alignment: Alignment.centerLeft,
                        child:
                            room.isSpace && room.membership == Membership.join
                            ? Text(
                                key: const ValueKey('space'),
                                L10n.of(
                                  context,
                                ).countChats(room.spaceChildren.length),
                              )
                            : typingText.isNotEmpty
                            ? Text(
                                key: const ValueKey('typing'),
                                typingText,
                                style: TextStyle(
                                  color: theme.colorScheme.primary,
                                ),
                                maxLines: 1,
                                softWrap: false,
                              )
                            : FutureBuilder(
                                key: ValueKey(
                                  '${lastEvent?.eventId}_${lastEvent?.type}_${lastEvent?.redacted}',
                                ),
                                future: needLastEventSender
                                    ? lastEvent.fetchSenderUser()
                                    : null,
                                builder: (context, snapshot) {
                                  var body = lastEvent?.calcLocalizedPlainText(
                                    MatrixLocals(L10n.of(context)),
                                    hideReply: true,
                                    hideEdit: true,
                                    removeMarkdown: true,
                                  );
                                  // Messenger: veraltete oder verdeckte Vorschauen.
                                  if (lastEvent?.isCleared ?? false) {
                                    // Messenger (Chat leeren): keine Vorschau.
                                    body = '';
                                  } else if (StaleLastEvents.isHiddenPreview(
                                    lastEvent,
                                  )) {
                                    body = null;
                                  } else if (StaleLastEvents.isPlaceholder(
                                        lastEvent,
                                      ) ||
                                      StaleLastEvents.isUndecryptable(
                                        lastEvent,
                                      )) {
                                    // Messenger: nicht Entschlüsseltes wartet
                                    // auf den Schlüssel (StaleLastEvents).
                                    body = '…';
                                  } else if (lastEvent != null &&
                                      body != null &&
                                      (!isDirectChat ||
                                          directChatMatrixId !=
                                              room.lastEvent?.senderId)) {
                                    body = L10n.of(context).senderMessage(
                                      lastEvent.senderId == room.client.userID
                                          ? L10n.of(context).you
                                          : snapshot.data
                                                    ?.calcCleanDisplayname() ??
                                                lastEvent
                                                    .senderFromMemoryOrFallback
                                                    .calcCleanDisplayname(),
                                      body,
                                    );
                                  }
                                  // Messenger: Namen ohne Netz-Endungen.
                                  if (body != null) {
                                    body = withoutNetworkSuffix(body);
                                  }
                                  return Text(
                                    room.membership == Membership.invite
                                        ? room
                                                  .getState(
                                                    EventTypes.RoomMember,
                                                    room.client.userID!,
                                                  )
                                                  ?.content
                                                  .tryGet<String>('reason') ??
                                              (isDirectChat
                                                  ? L10n.of(
                                                      context,
                                                    ).newChatRequest
                                                  : L10n.of(
                                                      context,
                                                    ).inviteGroupChat)
                                        : body ??
                                              L10n.of(context).noMessagesYet,
                                    softWrap: false,
                                    maxLines: room.notificationCount >= 1
                                        ? 2
                                        : 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      decoration:
                                          room.lastEvent?.redacted == true
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    UnreadBubble(room: room),
                    // Messenger: „…“ beim Darüberfahren klappt weich auf.
                    MotionReveal(
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: hovered && onLongPress != null
                          ? Builder(
                              builder: (context) => IconButton(
                                iconSize: 20,
                                padding: EdgeInsets.zero,
                                hoverColor: Colors.transparent,
                                splashColor: Colors.transparent,
                                mouseCursor: MouseCursor.defer,
                                constraints: const BoxConstraints(),
                                style: IconButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: Icon(Icons.adaptive.more_outlined),
                                onPressed: () => onLongPress(context),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
                onTap: onTap,
                trailing: onForget == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.delete_outlined),
                        onPressed: onForget,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
