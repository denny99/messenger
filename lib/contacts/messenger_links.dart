import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

/// matrix:-Links auf dem Mac und unter Linux, etwa der Link „Messenger“ aus
/// dem Adressbuch.
///
/// iOS reicht geöffnete URLs selbst an den Router weiter (Deep Linking ist
/// dort seit Flutter 3.27 an), macOS und Linux nicht. Dort fängt
/// macos/Runner/MainFlutterWindow.swift bzw. linux/runner/desktop_channels.cc
/// sie ab und liefert sie über diesen Kanal (unter Linux auch Links mit dem
/// Schema der App, die ein zweiter Aufruf an die laufende App weiterreicht);
/// Links vom Kaltstart hebt die native Seite auf, bis die App sie mit
/// takePending abholt.
abstract final class MessengerLinks {
  static const _channel = MethodChannel('com.deltastone.chat/links');

  /// Aus dem initState der Chatliste: dann ist man angemeldet und der Router
  /// steht. Mehrfaches Aufrufen ersetzt nur den Empfänger.
  static void listen(void Function(String url) open) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.macOS &&
            defaultTargetPlatform != TargetPlatform.linux)) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) {
        open(call.arguments as String);
      }
    });
    _channel
        .invokeListMethod<String>('takePending')
        .then((urls) => urls?.forEach(open))
        .catchError((Object e, StackTrace s) {
          Logs().w('Links vom Start nicht abholbar', e, s);
        });
  }
}
