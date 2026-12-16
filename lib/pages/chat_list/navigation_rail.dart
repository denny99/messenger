// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/app_shortcuts.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_list/navi_rail_item.dart';
import 'package:fluffychat/pages/chat_list/space_filter_chips.dart';
import 'package:fluffychat/pages/chat_list/start_chat_fab.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class SpacesNavigationRail extends StatefulWidget {
  final String? activeSpaceId;
  final void Function() onGoToChats;
  final void Function(String) onGoToSpaceId;

  const SpacesNavigationRail({
    required this.activeSpaceId,
    required this.onGoToChats,
    required this.onGoToSpaceId,
    super.key,
  });

  @override
  State<SpacesNavigationRail> createState() => _SpacesNavigationRailState();
}

class _SpacesNavigationRailState extends State<SpacesNavigationRail> {
  Future<void> _moveSpace(List<Room> spaces, int from, int to) async {
    final moved = [...spaces];
    moved.insert(to, moved.removeAt(from));
    final saved = showFutureLoadingDialog(
      context: context,
      future: () => saveSpaceOrder(moved).whenComplete(() {
        if (mounted) setState(() {});
      }),
    );
    setState(() {});
    await saved;
  }

  @override
  Widget build(BuildContext context) {
    final client = Matrix.of(context).client;
    final coloredMode = !FluffyThemes.isColumnMode(context);
    final theme = Theme.of(context);
    final contactsActive =
        GoRouter.of(context).state.uri.path == '/rooms/contacts';
    return Material(
      color: coloredMode ? theme.colorScheme.surfaceContainer : null,
      child: SafeArea(
        child: StreamBuilder(
          key: ValueKey(client.userID.toString()),
          stream: client.onSync.stream
              .where((s) => s.hasRoomUpdate)
              .rateLimit(const Duration(seconds: 1)),
          builder: (context, _) {
            final allSpaces = topLevelSpaces(client);

            return SizedBox(
              width: FluffyThemes.isColumnMode(context)
                  ? FluffyThemes.navRailWidth
                  : FluffyThemes.navRailWidth - 8,
              child: Column(
                children: [
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      buildDefaultDragHandles: false,
                      onReorderItem: (from, to) =>
                          _moveSpace(allSpaces, from, to),
                      header: Column(
                        children: [
                          NaviRailItem(
                            isSelected:
                                widget.activeSpaceId == null && !contactsActive,
                            onTap: () {
                              if (contactsActive) context.go('/rooms');
                              widget.onGoToChats();
                            },
                            icon: const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: Icon(Icons.forum_outlined),
                            ),
                            selectedIcon: const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: Icon(Icons.forum),
                            ),
                            toolTip: L10n.of(context).chats,
                            unreadBadgeFilter: (room) => true,
                          ),
                          NaviRailItem(
                            isSelected: contactsActive,
                            onTap: () => context.go('/rooms/contacts'),
                            icon: const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: Icon(Icons.contacts_outlined),
                            ),
                            selectedIcon: const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: Icon(Icons.contacts),
                            ),
                            toolTip: L10n.of(context).contactsTitle,
                          ),
                        ],
                      ),
                      footer: NaviRailItem(
                        isSelected: false,
                        onTap: () => context.go('/rooms/newspace'),
                        icon: const Padding(
                          padding: EdgeInsets.all(12.0),
                          child: Icon(Icons.add),
                        ),
                        toolTip: L10n.of(context).createNewSpace,
                      ),
                      itemCount: allSpaces.length,
                      itemBuilder: (context, i) {
                        final space = allSpaces[i];
                        final displayname = space.getDisplayNameWithoutBots(
                          MatrixLocals(L10n.of(context)),
                        );
                        final roomIds = roomsInSpace(space);
                        return _SpaceDragListener(
                          key: ValueKey(space.id),
                          index: i,
                          child: NaviRailItem(
                            toolTip: displayname,
                            isSelected: widget.activeSpaceId == space.id,
                            onTap: () => widget.onGoToSpaceId(space.id),
                            unreadBadgeFilter: (room) =>
                                roomIds.contains(room.id),
                            icon: Avatar(
                              mxContent: space.avatar,
                              name: displayname,
                              //size: 36,
                              shapeBorder: RoundedSuperellipseBorder(
                                side: BorderSide(
                                  width: 1,
                                  color: Theme.of(context).dividerColor,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppConfig.spaceBorderRadius,
                                ),
                              ),
                              borderRadius: BorderRadius.circular(
                                AppConfig.spaceBorderRadius,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (hasPhoneShortcuts) ...[
                    NaviRailItem(
                      isSelected: false,
                      onTap: () => openPhoneApp(context),
                      icon: const Padding(
                        padding: EdgeInsets.all(12.0),
                        child: Icon(Icons.phone_outlined),
                      ),
                      toolTip: L10n.of(context).networkPhoneApp,
                    ),
                    NaviRailItem(
                      isSelected: false,
                      onTap: () => openMessagesApp(context),
                      icon: const Padding(
                        padding: EdgeInsets.all(12.0),
                        child: Icon(Icons.sms_outlined),
                      ),
                      toolTip: L10n.of(context).messages,
                    ),
                  ],
                  NaviRailItem(
                    isSelected: false,
                    onTap: openClaudeApp,
                    icon: Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/networks/claude.png',
                          width: 32,
                          height: 32,
                        ),
                      ),
                    ),
                    toolTip: 'Claude',
                  ),
                  if (FluffyThemes.isColumnMode(context))
                    Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: StartChatFab(),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Nur mit der Maus, weil auf Touch dieselbe Geste die Leiste scrollt. Flutter
/// zieht mit der Maus schon ab 1 px, dann öffnet ein verwackelter Klick den
/// Space nicht mehr.
class _SpaceDragListener extends ReorderableDragStartListener {
  const _SpaceDragListener({
    required super.index,
    required super.child,
    super.key,
  });

  @override
  MultiDragGestureRecognizer createRecognizer() =>
      _SpaceDragRecognizer(debugOwner: this);
}

class _SpaceDragRecognizer extends MultiDragGestureRecognizer {
  _SpaceDragRecognizer({required super.debugOwner})
    : super(supportedDevices: {PointerDeviceKind.mouse});

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _SpaceDragPointerState(event.position, event.kind, gestureSettings);

  @override
  String get debugDescription => 'space drag';
}

class _SpaceDragPointerState extends MultiDragPointerState {
  _SpaceDragPointerState(
    super.initialPosition,
    super.kind,
    super.gestureSettings,
  );

  @override
  void checkForResolutionAfterMove() {
    if (pendingDelta!.distance > 8) resolve(GestureDisposition.accepted);
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) =>
      starter(initialPosition);
}
