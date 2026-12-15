import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_list/chat_list.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Spaces der obersten Ebene, wie die Seitenleiste sie zeigt: beigetretene
/// Spaces, die nicht Kind eines anderen Spaces sind (direkte Zyklen A <-> B
/// bleiben sichtbar).
List<Room> topLevelSpaces(Client client) {
  bool isChild(Room parent, Room child) =>
      parent.spaceChildren.any((spaceChild) => spaceChild.roomId == child.id);
  final spaces = client.rooms
      .where((room) => room.isSpace && room.membership == Membership.join)
      .toList();
  spaces.removeWhere(
    (space) => spaces.any(
      (parent) => isChild(parent, space) && !isChild(space, parent),
    ),
  );
  return spaces;
}

/// Spaces als Filter-Chips am Ende der Chip-Zeile über der Chatliste, für
/// Handys ohne Seitenleiste. Tippen öffnet den Space, „+“ legt einen neuen an.
List<Widget> spaceFilterChips(
  BuildContext context,
  ChatListController controller,
) {
  final l10n = L10n.of(context);
  final theme = Theme.of(context);
  final shape = RoundedSuperellipseBorder(
    side: BorderSide(width: 1, color: theme.dividerColor),
    borderRadius: BorderRadius.circular(AppConfig.spaceBorderRadius / 2),
  );
  Widget chip(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4.0),
    child: Center(child: child),
  );
  Widget spaceChip(Room space) {
    final name = space.getDisplayNameWithoutBots(MatrixLocals(l10n));
    return chip(
      FilterChip(
        selected: controller.activeSpaceId == space.id,
        showCheckmark: false,
        avatar: Avatar(
          mxContent: space.avatar,
          name: name,
          size: 24,
          shapeBorder: shape,
          borderRadius: BorderRadius.circular(AppConfig.spaceBorderRadius / 2),
        ),
        label: Text(name),
        onSelected: (_) => controller.activeSpaceId == space.id
            ? controller.clearActiveSpace()
            : controller.setActiveSpace(space.id),
      ),
    );
  }

  return [
    for (final space in topLevelSpaces(Matrix.of(context).client))
      spaceChip(space),
    chip(
      ActionChip(
        tooltip: l10n.createNewSpace,
        label: const Icon(Icons.add, size: 18),
        onPressed: () => context.go('/rooms/newspace'),
      ),
    ),
  ];
}
