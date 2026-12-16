// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/pages/chat_list/messenger_bottom_bar.dart';
import 'package:fluffychat/pages/chat_list/navigation_rail.dart';
import 'package:fluffychat/pages/chat_list/start_chat_fab.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_list_body.dart';

class ChatListView extends StatelessWidget {
  final ChatListController controller;

  const ChatListView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    // Messenger: auf dem Handy (kein Spaltenmodus) ersetzt die untere
    // Leiste die Seitenleiste; displayNavigationRail blendet sie dort nicht
    // mehr ein.
    final isColumnMode = FluffyThemes.isColumnMode(context);
    return PopScope(
      canPop: !controller.isSearchMode && controller.activeSpaceId == null,
      onPopInvokedWithResult: (pop, _) {
        if (pop) return;
        if (controller.activeSpaceId != null) {
          controller.clearActiveSpace();
          return;
        }
        if (controller.isSearchMode) {
          controller.cancelSearch();
          return;
        }
      },
      child: Row(
        children: [
          if (isColumnMode) ...[
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: SpacesNavigationRail(
                activeSpaceId: controller.activeSpaceId,
                onGoToChats: controller.clearActiveSpace,
                onGoToSpaceId: controller.setActiveSpace,
              ),
            ),
            Container(width: 1, color: Theme.of(context).dividerColor),
          ],
          Expanded(
            child: GestureDetector(
              onTap: FocusManager.instance.primaryFocus?.unfocus,
              excludeFromSemantics: true,
              behavior: HitTestBehavior.translucent,
              child: Scaffold(
                body: Material(child: ChatListViewBody(controller)),
                // Messenger: untere Leiste auf dem Handy, nicht während der
                // Suche (dort ist ohnehin die Tastatur offen); sie gleitet
                // weich hinaus und wieder herein. Ohne Leiste bleibt der
                // sichere Rand unten frei, wie zuvor ohne Leiste.
                bottomNavigationBar: isColumnMode
                    ? null
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: MediaQuery.paddingOf(context).bottom,
                        ),
                        child: MotionReveal(
                          child: controller.isSearchMode
                              ? null
                              : MessengerBottomBar(
                                  selected: MessengerTab.chats,
                                  onReselectChats: controller.clearActiveSpace,
                                ),
                        ),
                      ),
                // Messenger: der Knopf geht während Suche und Space klein
                // und blass, statt zu verschwinden.
                floatingActionButton: isColumnMode
                    ? null
                    : MotionPop(
                        visible:
                            !controller.isSearchMode &&
                            controller.activeSpaceId == null,
                        alignment: Alignment.bottomRight,
                        child: ValueListenableBuilder(
                          valueListenable: controller.scrolledToTop,
                          builder: (context, scrolledToTop, _) =>
                              StartChatFab(extended: scrolledToTop),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
