import 'package:dbus/dbus.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

/// Die Zahl der ungelesenen Chats am App-Symbol der Taskleiste unter Linux.
///
/// KDE Plasma (und Docks wie Dash to Dock, Plank) hören auf das D-Bus-Signal
/// `com.canonical.Unity.LauncherEntry.Update` und ordnen es über den Namen
/// der Desktop-Datei der App zu. Die Desktop-Datei heißt wie die GTK-App-ID
/// (`APPLICATION_ID` in linux/CMakeLists.txt, gleich [AppConfig.appId]).
abstract final class LinuxLauncherBadge {
  static const _interface = 'com.canonical.Unity.LauncherEntry';
  static final _path = DBusObjectPath('/com/deltastone/chat');

  @visibleForTesting
  static const appUri = 'application://${AppConfig.appId}.desktop';

  static DBusClient? _bus;

  /// Die Werte des Signals: App-URI und `{count, count-visible}`; bei 0
  /// blendet die Taskleiste die Zahl aus.
  @visibleForTesting
  static List<DBusValue> updateValues(int count) => [
    const DBusString(appUri),
    DBusDict.stringVariant({
      'count': DBusInt64(count),
      'count-visible': DBusBoolean(count > 0),
    }),
  ];

  /// Setzt die Zahl; ohne Session-Bus passiert nichts außer einem Log.
  static Future<void> set(int count) async {
    try {
      await (_bus ??= DBusClient.session()).emitSignal(
        path: _path,
        interface: _interface,
        name: 'Update',
        values: updateValues(count),
      );
    } catch (e) {
      Logs().w('Zahl am App-Symbol (D-Bus) nicht setzbar', e);
    }
  }
}
