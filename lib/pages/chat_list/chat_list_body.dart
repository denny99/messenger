// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/pages/chat_list/chat_list_item.dart';
import 'package:fluffychat/pages/chat_list/chat_swipe_actions.dart';
import 'package:fluffychat/pages/chat_list/contact_search_results.dart';
import 'package:fluffychat/pages/chat_list/dummy_chat_list_item.dart';
import 'package:fluffychat/pages/chat_list/search_title.dart';
import 'package:fluffychat/pages/chat_list/space_filter_chips.dart';
import 'package:fluffychat/pages/chat_list/space_view.dart';
import 'package:fluffychat/person_chat/person_chat_list_item.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/room_push_rule_state_extension.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/public_room_dialog.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/empty_state.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../config/themes.dart';
import '../../widgets/adaptive_dialogs/user_dialog.dart';
import '../../widgets/matrix.dart';
import 'chat_list_header.dart';

class ChatListViewBody extends StatelessWidget {
  final ChatListController controller;

  const ChatListViewBody(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final client = Matrix.of(context).client;
    final activeSpace = controller.activeSpaceId;
    if (activeSpace != null) {
      return SpaceView(
        key: ValueKey(activeSpace),
        spaceId: activeSpace,
        onBack: controller.clearActiveSpace,
        onChatTab: controller.onChatTap,
        activeChat: controller.activeChat,
        setActiveSpace: controller.setActiveSpace,
      );
    }
    final spaces = client.rooms.where((r) => r.isSpace);
    final spaceDelegateCandidates = <String, Room>{};
    for (final space in spaces) {
      for (final spaceChild in space.spaceChildren) {
        final roomId = spaceChild.roomId;
        if (roomId == null) continue;
        spaceDelegateCandidates[roomId] = space;
      }
    }

    final publicRooms = controller.roomSearchResult?.chunk
        .where((room) => room.roomType != 'm.space')
        .toList();
    final publicSpaces = controller.roomSearchResult?.chunk
        .where((room) => room.roomType == 'm.space')
        .toList();
    final userSearchResult = controller.userSearchResult;
    const dummyChatCount = 4;
    final filter = controller.searchController.text.toLowerCase();
    // Messenger: schmale Chatliste in mittleren Fenstern, nur Bild, Name und
    // Ungelesen; die Filter als Auswahlknopf statt Chips.
    final compact = FluffyThemes.isCompactChatList(context);
    return StreamBuilder(
      key: ValueKey(client.userID.toString()),
      stream: PersonChats.of(client).withChanges(
        client.onSync.stream
            .where((s) => s.hasRoomUpdate || s.hasPushRuleStateUpdate)
            .rateLimit(const Duration(seconds: 1)),
      ),
      builder: (context, _) {
        final rooms = controller.filteredRooms
            .where(
              (room) =>
                  !AppSettings.hideRoomsInSpaces.value ||
                  spaceDelegateCandidates[room.id] == null,
            )
            .toList();
        // Zusammengeführte Personen stehen nur einmal in der Liste; Chats
        // ohne Nachricht (meist von Bridge-Einladungen) ans Ende.
        final entries = emptyChatsLast(
          PersonChats.of(client).index.value.collapse(rooms),
          isEmptyChatListEntry,
        );

        return SlidableAutoCloseBehavior(
          child: CustomScrollView(
            controller: controller.scrollController,
            slivers: [
              ChatListHeader(controller: controller),
              SliverList(
                delegate: SliverChildListDelegate([
                  // Messenger: die Suchergebnisse klappen mit der Suche auf
                  // und zu, die Filterleiste umgekehrt.
                  MotionReveal(
                    child: controller.isSearchMode
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ContactSearchResults(
                                client: client,
                                query: controller.searchController.text,
                              ),
                              SearchTitle(
                                title: L10n.of(context).publicRooms,
                                icon: const Icon(Icons.explore_outlined),
                              ),
                              PublicRoomsHorizontalList(
                                publicRooms: publicRooms,
                              ),
                              SearchTitle(
                                title: L10n.of(context).publicSpaces,
                                icon: const Icon(Icons.workspaces_outlined),
                              ),
                              PublicRoomsHorizontalList(
                                publicRooms: publicSpaces,
                              ),
                              SearchTitle(
                                title: L10n.of(context).users,
                                icon: const Icon(Icons.group_outlined),
                              ),
                              AnimatedContainer(
                                clipBehavior: Clip.hardEdge,
                                decoration: const BoxDecoration(),
                                height:
                                    userSearchResult == null ||
                                        userSearchResult.results.isEmpty
                                    ? 0
                                    : 106,
                                duration: FluffyThemes.animationDuration,
                                curve: FluffyThemes.animationCurve,
                                child: userSearchResult == null
                                    ? null
                                    : ListView.builder(
                                        scrollDirection: Axis.horizontal,
                                        itemCount:
                                            userSearchResult.results.length,
                                        itemBuilder: (context, i) =>
                                            _SearchItem(
                                              title:
                                                  userSearchResult
                                                      .results[i]
                                                      .displayName ??
                                                  userSearchResult
                                                      .results[i]
                                                      .userId
                                                      .localpart,
                                              avatar: userSearchResult
                                                  .results[i]
                                                  .avatarUrl,
                                              onPressed: () => UserDialog.show(
                                                context: context,
                                                profile:
                                                    userSearchResult.results[i],
                                              ),
                                            ),
                                      ),
                              ),
                            ],
                          )
                        : null,
                  ),
                  MotionReveal(
                    child: client.rooms.isNotEmpty && !controller.isSearchMode
                        ? compact
                              ? _CompactFilterButton(controller)
                              : Container(
                                  height: 36 + 8 + 8,
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: ListView(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12.0,
                                    ),
                                    shrinkWrap: true,
                                    scrollDirection: Axis.horizontal,
                                    children: [
                                      ...ActiveFilter.values
                                          .where(
                                            (filter) =>
                                                filter != ActiveFilter.tag,
                                          )
                                          .map(
                                            (filter) => Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 4.0,
                                                  ),
                                              child: Center(
                                                child: FilterChip(
                                                  selected:
                                                      filter ==
                                                      controller.activeFilter,
                                                  onSelected: (_) => controller
                                                      .setActiveFilter(
                                                        filter,
                                                        null,
                                                      ),
                                                  label: Text(
                                                    filter.toLocalizedString(
                                                      context,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ...controller.roomTags.entries.map(
                                        (entry) => Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4.0,
                                          ),
                                          child: Center(
                                            child: FilterChip(
                                              selected:
                                                  entry.key ==
                                                  controller.activeTag,
                                              onSelected: (_) =>
                                                  controller.setActiveFilter(
                                                    ActiveFilter.tag,
                                                    entry.key,
                                                  ),
                                              // Messenger: Archiv-Tag übersetzt.
                                              label: Text(
                                                roomTagLabel(
                                                  L10n.of(context),
                                                  entry.key,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Messenger: ohne Seitenleiste (Handy) stehen die
                                      // Spaces als Chips am Ende der Zeile.
                                      if (!FluffyThemes.isColumnMode(context))
                                        ...spaceFilterChips(
                                          context,
                                          controller,
                                        ),
                                    ],
                                  ),
                                )
                        : null,
                  ),
                  MotionReveal(
                    child: controller.isSearchMode
                        ? SearchTitle(
                            title: L10n.of(context).chats,
                            icon: const Icon(Icons.forum_outlined),
                          )
                        : null,
                  ),
                  // Messenger (Leere Seiten): das Logo statt Sprechblase und
                  // Platzhaltern; mit Suche oder Filter eigene Texte. Es
                  // klappt weich auf und zu, ein anderer Text blendet über.
                  MotionReveal(
                    child: client.prevBatch != null && rooms.isEmpty
                        ? MotionSwitcher(
                            scale: 0.96,
                            duration: Motion.medium,
                            child: controller.isSearchMode
                                ? EmptyState(
                                    key: const ValueKey('search'),
                                    kind: EmptyStateKind.noResults,
                                    text: L10n.of(
                                      context,
                                    ).emptyStateNoChatsFound,
                                    logoSize: 72,
                                  )
                                : client.rooms.isEmpty
                                ? EmptyState(
                                    key: const ValueKey('none'),
                                    kind: EmptyStateKind.empty,
                                    text: L10n.of(context).emptyStateNoChats,
                                    detail: L10n.of(
                                      context,
                                    ).emptyStateNoChatsDetail,
                                  )
                                : EmptyState(
                                    key: const ValueKey('filter'),
                                    kind: EmptyStateKind.empty,
                                    text: L10n.of(
                                      context,
                                    ).emptyStateNoChatsInFilter,
                                  ),
                          )
                        : null,
                  ),
                ]),
              ),
              // Messenger: die Liste blendet ein, wenn die Platzhalter des
              // ersten Ladens gehen oder ein anderer Filter gilt.
              _ChatListFade(
                changeKey: (
                  client.prevBatch != null,
                  controller.activeFilter,
                  controller.activeTag,
                ),
                sliver: client.prevBatch == null
                    // Messenger (Leere Seiten): ohne Verbindung und ohne
                    // geladene Chats schläft das Logo statt der Platzhalter;
                    // der Wechsel blendet über.
                    ? SliverToBoxAdapter(
                        child: StreamBuilder(
                          stream: client.onSyncStatus.stream,
                          builder: (context, _) => MotionSwitcher(
                            scale: 1,
                            duration: Motion.medium,
                            child:
                                client.onSyncStatus.value?.status ==
                                    SyncStatus.error
                                ? EmptyState(
                                    key: const ValueKey('offline'),
                                    kind: EmptyStateKind.offline,
                                    text: L10n.of(context).emptyStateOffline,
                                    detail: L10n.of(context)
                                        .emptyStateOfflineDetail(
                                          AppConfig.appName,
                                        ),
                                  )
                                : Column(
                                    key: const ValueKey('loading'),
                                    children: [
                                      for (var i = 0; i < dummyChatCount; i++)
                                        DummyChatListItem(
                                          opacity:
                                              (dummyChatCount - i) /
                                              dummyChatCount,
                                          animate: true,
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                      )
                    : SliverSafeArea(
                        top: false,
                        sliver: SliverList.builder(
                          itemCount: entries.length,
                          itemBuilder: (BuildContext context, int i) {
                            final entry = entries[i];
                            // Messenger: Räume ohne Person (Gruppen, Bot-Chats)
                            // sehen aus wie bisher; der Tipp führt über
                            // `/rooms/<id>` in den Personen-Chat.
                            if (entry is PersonChat && entry.isRoomOnly) {
                              final room = entry.rooms.single;
                              final space = spaceDelegateCandidates[room.id];
                              return ChatSwipeActions(
                                key: Key('chat_list_swipe_${room.id}'),
                                rooms: [room],
                                child: ChatListItem(
                                  room,
                                  space: space,
                                  key: Key('chat_list_item_${room.id}'),
                                  compact: compact,
                                  filter: filter,
                                  onTap: () => controller.onChatTap(room),
                                  onLongPress: (context, [globalPosition]) =>
                                      controller.chatContextAction(
                                        room,
                                        context,
                                        space,
                                        globalPosition,
                                      ),
                                  activeChat:
                                      controller.activeChat == room.id ||
                                      controller.activeChat ==
                                          personChatActiveId(entry.key),
                                ),
                              );
                            }
                            if (entry is PersonChat) {
                              return ChatSwipeActions(
                                key: Key('person_chat_swipe_${entry.key}'),
                                rooms: entry.rooms.toList(),
                                name: entry.name,
                                child: PersonChatListItem(
                                  entry,
                                  key: Key('person_chat_item_${entry.key}'),
                                  compact: compact,
                                  filter: filter,
                                  onTap: () => context.go(entry.route),
                                  // Messenger: Kontextmenü für den neuesten Raum;
                                  // Stumm, Gelesen, Anheften … gelten für alle.
                                  onLongPress: (context, [globalPosition]) =>
                                      controller.chatContextAction(
                                        entry.newestChat.room,
                                        context,
                                        null,
                                        globalPosition,
                                        entry.rooms.toList(),
                                        entry.name,
                                      ),
                                  activeChat:
                                      controller.activeChat ==
                                          personChatActiveId(entry.key) ||
                                      entry.chatOf(
                                            controller.activeChat ?? '',
                                          ) !=
                                          null,
                                ),
                              );
                            }
                            final room = entry as Room;
                            final space = spaceDelegateCandidates[room.id];
                            return ChatSwipeActions(
                              key: Key('chat_list_swipe_${room.id}'),
                              rooms: [room],
                              child: ChatListItem(
                                room,
                                space: space,
                                key: Key('chat_list_item_${room.id}'),
                                compact: compact,
                                filter: filter,
                                onTap: () => controller.onChatTap(room),
                                onLongPress: (context, [globalPosition]) =>
                                    controller.chatContextAction(
                                      room,
                                      context,
                                      space,
                                      globalPosition,
                                    ),
                                activeChat: controller.activeChat == room.id,
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Messenger: blendet die Chatliste ein, sobald sich [changeKey] ändert
/// (erstes Laden fertig, anderer Filter), statt sie umspringen zu lassen.
/// Beim ersten Aufbau und beim Scrollen bewegt sich nichts.
class _ChatListFade extends StatefulWidget {
  final Object changeKey;
  final Widget sliver;

  const _ChatListFade({required this.changeKey, required this.sliver});

  @override
  State<_ChatListFade> createState() => _ChatListFadeState();
}

class _ChatListFadeState extends State<_ChatListFade>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  late final _opacity = CurvedAnimation(
    parent: _controller,
    curve: Motion.curve,
  );

  @override
  void didUpdateWidget(_ChatListFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.changeKey != widget.changeKey) {
      _controller.duration = Motion.of(context, Motion.medium);
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SliverFadeTransition(opacity: _opacity, sliver: widget.sliver);
}

class PublicRoomsHorizontalList extends StatelessWidget {
  const PublicRoomsHorizontalList({super.key, required this.publicRooms});

  final List<PublishedRoomsChunk>? publicRooms;

  @override
  Widget build(BuildContext context) {
    final publicRooms = this.publicRooms;
    return AnimatedContainer(
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      height: publicRooms == null || publicRooms.isEmpty ? 0 : 106,
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      child: publicRooms == null
          ? null
          : ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: publicRooms.length,
              itemBuilder: (context, i) => _SearchItem(
                title:
                    publicRooms[i].name ??
                    publicRooms[i].canonicalAlias?.localpart ??
                    L10n.of(context).group,
                avatar: publicRooms[i].avatarUrl,
                onPressed: () => showAppDialog(
                  context: context,
                  barrierDismissible: true,
                  builder: (c) => PublicRoomDialog(
                    roomAlias:
                        publicRooms[i].canonicalAlias ?? publicRooms[i].roomId,
                    chunk: publicRooms[i],
                  ),
                ),
              ),
            ),
    );
  }
}

class _SearchItem extends StatelessWidget {
  final String title;
  final Uri? avatar;
  final void Function() onPressed;

  const _SearchItem({
    required this.title,
    this.avatar,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onPressed,
    child: SizedBox(
      width: 84,
      child: Column(
        mainAxisSize: .min,
        children: [
          const SizedBox(height: 8),
          Avatar(mxContent: avatar, name: title),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              title,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Messenger: Filter der kompakten Chatliste als ein Knopf mit dem gewählten
/// Filter; das Menü bietet dieselben Filter wie die Chips der breiten Liste.
class _CompactFilterButton extends StatelessWidget {
  final ChatListController controller;

  const _CompactFilterButton(this.controller);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final activeTag = controller.activeTag;
    final label =
        controller.activeFilter == ActiveFilter.tag && activeTag != null
        ? roomTagLabel(l10n, activeTag)
        : controller.activeFilter.toLocalizedString(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<(ActiveFilter, String?)>(
          initialValue: (controller.activeFilter, activeTag),
          onSelected: (value) => controller.setActiveFilter(value.$1, value.$2),
          itemBuilder: (context) => [
            for (final filter in ActiveFilter.values.where(
              (filter) => filter != ActiveFilter.tag,
            ))
              PopupMenuItem(
                value: (filter, null),
                child: Text(filter.toLocalizedString(context)),
              ),
            for (final tag in controller.roomTags.keys)
              PopupMenuItem(
                value: (ActiveFilter.tag, tag),
                child: Text(roomTagLabel(l10n, tag)),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.filter_list,
                  size: 18,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_drop_down,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
