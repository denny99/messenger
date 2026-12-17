import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat_list/chat_swipe_actions.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/read_marker_extension.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

/// Ein ungelesener Chat im Menü am App-Symbol.
class AppIconMenuRoom {
  final String roomId;
  final String title;
  final int count;

  const AppIconMenuRoom(this.roomId, this.title, this.count);

  Map<String, Object> toJson() => {
    'id': roomId,
    'title': title,
    'count': count,
  };
}

/// Messenger: Menü am App-Symbol, Rechtsklick aufs Dock-Symbol und das Symbol
/// in der Menüleiste am Mac, langes Drücken aufs App-Symbol am iPhone und das
/// Tray-Symbol unter Linux. Es bietet „Alles als gelesen markieren“ und die
/// ungelesenen Chats; in Menüleiste und Tray dazu „Fenster öffnen“ und
/// „Beenden“, denn Schließen blendet das Fenster dort nur aus.
///
/// Die App schickt die Liste nach jedem Sync an die native Seite
/// (macos/Runner/MainFlutterWindow.swift und ios/Runner/AppDelegate.swift,
/// AppIconMenu; linux/runner/tray_icon.cc), dazu die festen Einträge in der
/// Sprache der App (`labels`).
/// Die meldet eine Auswahl zurück: `read_all` oder
/// `room:<roomId>`. Eine Auswahl vom Kaltstart hebt sie auf, bis die App sie
/// mit takePending abholt.
abstract final class AppIconMenu {
  static const _channel = MethodChannel('com.deltastone.chat/app_menu');

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  static String? _sent;

  /// So viele Chats zeigt das Dock-Menü am Mac höchstens
  /// (AppIconMenu.maxRooms in macos/Runner/MainFlutterWindow.swift, ebenso
  /// kMaxRooms in linux/runner/tray_icon.cc).
  static const _dockMaxRooms = 15;

  /// Nach jedem Sync: schickt die ungelesenen Chats, wenn sie sich geändert
  /// haben, mit den Texten in der Sprache von [l10n].
  static void update(L10n l10n, Iterable<Client> clients) {
    if (!supported) return;
    final rooms = unreadMenuRooms(clients.expand((c) => c.rooms));
    final args = menuArguments(l10n, rooms, dockMaxRooms: _dockMaxRooms);
    final json = jsonEncode(args);
    if (json == _sent) return;
    _sent = json;
    _channel
        .invokeMethod<void>('setItems', args)
        .catchError((Object e) => Logs().w('Menü am App-Symbol', e));
  }

  /// Aus dem initState der Chatliste, wie MessengerLinks.listen.
  static void listen({
    required void Function(String roomId) openRoom,
    required Future<void> Function() readAll,
  }) {
    if (!supported) return;
    void handle(String action) {
      if (action == 'read_all') {
        readAll().catchError(
          (Object e) => Logs().w('Alles gelesen fehlgeschlagen', e),
        );
      } else if (action.startsWith('room:')) {
        openRoom(action.substring(5));
      }
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'action' && call.arguments is String) {
        handle(call.arguments as String);
      }
    });
    _channel
        .invokeMethod<String>('takePending')
        .then((action) {
          if (action != null) handle(action);
        })
        .catchError((Object e) {
          Logs().w('Menü-Auswahl vom Start', e);
        });
  }
}

/// Was `setItems` an die native Seite schickt: die Chats (`rooms`, je mit
/// `subtitle` für die Schnellaktion am iPhone) und die festen Einträge
/// (`labels`); `more` nur, wenn das Dock-Menü nicht alle Chats zeigt.
/// `openWindow` und `quit` brauchen nur die Menüleiste am Mac und das Tray unter
/// Linux.
@visibleForTesting
Map<String, Object> menuArguments(
  L10n l10n,
  List<AppIconMenuRoom> rooms, {
  required int dockMaxRooms,
}) => {
  'rooms': [
    for (final r in rooms)
      {...r.toJson(), 'subtitle': l10n.appMenuUnreadCount(r.count)},
  ],
  'labels': {
    'readAll': l10n.appMenuReadAll,
    'readAllShort': l10n.appMenuReadAllShort,
    'unreadChats': l10n.appMenuUnreadChats(rooms.length),
    'unread': l10n.unread,
    if (rooms.length > dockMaxRooms)
      'more': l10n.appMenuMoreChats(rooms.length - dockMaxRooms),
    'openWindow': l10n.appMenuOpenWindow,
    'quit': l10n.appMenuQuit,
  },
};

/// Die ungelesenen Chats für das Menü, der neueste zuerst. Wie die Zahl am
/// Symbol: ohne Spaces, mit Einladungen und Chats, die man als ungelesen
/// markiert hat.
@visibleForTesting
List<AppIconMenuRoom> unreadMenuRooms(Iterable<Room> rooms) {
  final unread = rooms.where(countsAsUnreadChat).toList()
    ..sort(
      (a, b) => b.latestEventReceivedTime.compareTo(a.latestEventReceivedTime),
    );
  return [
    for (final r in unread)
      AppIconMenuRoom(
        r.id,
        r.getDisplayNameWithoutBots(),
        r.notificationCount > 0 ? r.notificationCount : 1,
      ),
  ];
}

/// Setzt in jedem ungelesenen Chat die Lesemarke auf die letzte Nachricht,
/// auch in Chats, die die Liste ausblendet (Bridge-Bots). Einladungen bleiben,
/// die muss man annehmen oder ablehnen. Liefert die Zahl der Chats.
Future<int> markAllRoomsRead(Iterable<Room> rooms) async {
  var done = 0;
  for (final room in rooms.toList()) {
    if (room.isSpace || room.membership != Membership.join) continue;
    if (!room.isUnread) continue;
    try {
      // Messenger (#3764): auch über versteckte Reaktionen hinweg.
      if (room.notificationCount > 0 && room.lastEvent != null) {
        await room.markAsRead();
      } else if (room.markedUnread) {
        await room.markUnread(false);
      }
      done++;
    } catch (e, s) {
      Logs().w('Chat ${room.id} nicht als gelesen markiert', e, s);
    }
  }
  return done;
}
