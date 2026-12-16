import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

/// Messenger (Mac): eine gespeicherte Datei im Finder zeigen, mit ihrem
/// Ordner offen (macos/Runner/MainFlutterWindow.swift).
const _channel = MethodChannel('com.deltastone.chat/files');

/// Ob [revealFile] hier geht: am Mac über den Finder, unter Linux über den
/// Dateimanager (D-Bus `org.freedesktop.FileManager1`, z. B. Dolphin,
/// Nautilus).
bool get canRevealFiles => !kIsWeb && (Platform.isMacOS || Platform.isLinux);

Future<void> revealFile(String path) async {
  if (!kIsWeb && Platform.isLinux) return _revealOnLinux(path);
  await _channel.invokeMethod<void>('reveal', path);
}

/// Öffnet den Ordner von [path] im Dateimanager und markiert die Datei.
Future<void> _revealOnLinux(String path) async {
  final bus = DBusClient.session();
  try {
    await DBusRemoteObject(
      bus,
      name: 'org.freedesktop.FileManager1',
      path: DBusObjectPath('/org/freedesktop/FileManager1'),
    ).callMethod(
      'org.freedesktop.FileManager1',
      'ShowItems',
      fileManagerShowItemsArgs(path),
      replySignature: DBusSignature.empty,
    );
  } catch (e) {
    Logs().w('Dateimanager (D-Bus) nicht erreichbar', e);
  } finally {
    await bus.close();
  }
}

/// Die Argumente von `ShowItems`: die Datei als URI und eine leere
/// Startup-ID (kein Fokus-Token).
@visibleForTesting
List<DBusValue> fileManagerShowItemsArgs(String path) => [
  DBusArray.string([Uri.file(path).toString()]),
  const DBusString(''),
];
