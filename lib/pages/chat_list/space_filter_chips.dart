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
  // List.sort ist nicht stabil: bei Gleichstand zählt die bisherige Reihenfolge.
  final index = {for (final (i, space) in spaces.indexed) space.id: i};
  return spaces..sort((a, b) {
    final (orderA, orderB) = (_spaceOrder(a), _spaceOrder(b));
    final byOrder = orderA == null || orderB == null
        ? (orderA == null ? 1 : 0) - (orderB == null ? 1 : 0)
        : orderA.compareTo(orderB);
    return byOrder != 0 ? byOrder : index[a.id]!.compareTo(index[b.id]!);
  });
}

/// Feste Reihenfolge der Spaces wie in Element (MSC3230), als Raum-Einstellung
/// auf allen Geräten gleich. Spaces ohne Wert stehen dahinter.
const _spaceOrderType = 'org.matrix.msc3230.space_order';

String? _spaceOrder(Room space) =>
    space.roomAccountData[_spaceOrderType]?.content.tryGet<String>('order');

/// Speichert [spaces] in dieser Reihenfolge. Sie gilt sofort; was der Server
/// nicht annimmt, wird zurückgenommen.
Future<void> saveSpaceOrder(List<Room> spaces) async {
  final unsaved =
      <Room, ({BasicEvent? before, Map<String, Object?> content})>{};
  for (final (i, space) in spaces.indexed) {
    final content = {'order': '$i'.padLeft(3, '0')};
    if (_spaceOrder(space) == content['order']) continue;
    unsaved[space] = (
      before: space.roomAccountData[_spaceOrderType],
      content: content,
    );
    space.roomAccountData[_spaceOrderType] = BasicEvent(
      type: _spaceOrderType,
      content: content,
    );
  }
  try {
    for (final MapEntry(key: space, value: entry) in [...unsaved.entries]) {
      await space.client.setAccountDataPerRoom(
        space.client.userID!,
        space.id,
        _spaceOrderType,
        entry.content,
      );
      unsaved.remove(space);
    }
  } catch (_) {
    unsaved.forEach((space, entry) {
      final before = entry.before;
      before == null
          ? space.roomAccountData.remove(_spaceOrderType)
          : space.roomAccountData[_spaceOrderType] = before;
    });
    rethrow;
  }
}

/// Alle Räume in [space], auch die in seinen Unter-Spaces.
Set<String> roomsInSpace(Room space) {
  final ids = <String>{};
  void collect(Room parent) {
    for (final child in parent.spaceChildren) {
      final id = child.roomId;
      if (id == null || !ids.add(id)) continue;
      final room = parent.client.getRoomById(RoomId(id));
      if (room != null && room.isSpace) collect(room);
    }
  }

  collect(space);
  return ids;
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
