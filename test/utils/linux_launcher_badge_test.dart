import 'package:dbus/dbus.dart';
import 'package:fluffychat/utils/linux_launcher_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('App-URI nennt die Desktop-Datei der App', () {
    expect(
      LinuxLauncherBadge.appUri,
      'application://com.deltastone.chat-dev.desktop',
    );
  });

  test('Signatur und Werte des Update-Signals', () {
    final values = LinuxLauncherBadge.updateValues(3);
    expect(values.map((v) => v.signature.value).join(), 'sa{sv}');
    expect(values.first, const DBusString(LinuxLauncherBadge.appUri));
    expect(
      values.last,
      DBusDict.stringVariant({
        'count': const DBusInt64(3),
        'count-visible': const DBusBoolean(true),
      }),
    );
  });

  test('bei 0 ist die Zahl ausgeblendet', () {
    final dict = LinuxLauncherBadge.updateValues(0).last as DBusDict;
    expect(
      dict.children[const DBusString('count-visible')],
      const DBusVariant(DBusBoolean(false)),
    );
  });
}
