import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/utils/notification_background_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';

/// Messenger: „Antworten“ und „Als gelesen markieren“ direkt in der
/// Mitteilung einer neuen Nachricht, auf dem Mac und auf dem iPhone.
///
/// - Mac: Die App zeigt ihre Mitteilungen selbst
///   (lib/widgets/local_notifications_extension.dart) mit der Kategorie
///   [messageNotificationCategoryId]; flutter_local_notifications gibt die
///   Aktion an `notificationTap` im laufenden Programm.
/// - iPhone: Die Mitteilung kommt per APNs, die Notification Service
///   Extension setzt dieselbe Kategorie. flutter_local_notifications kümmert
///   sich nur um eigene Mitteilungen, deshalb nimmt `ios/Runner/AppDelegate.swift`
///   die Aktion an, startet eine Engine ohne Oberfläche mit
///   [notificationReplyMain] und reicht die Aktion über den Kanal
///   [_channelName] herein.
///
/// Kategorie und Aktions-IDs müssen zu `AppDelegate.swift` und
/// `NotificationService.swift` passen; die Aktions-IDs sind die Namen aus
/// [FluffyChatNotificationActions].
const messageNotificationCategoryId = 'message';

const _channelName = 'com.deltastone.chat/notification_reply';

/// Name des Ports, über den die Engine der Mitteilung eine Aktion an die
/// laufende App gibt (nur iPhone; Android nutzt `main_isolate`).
const notificationReplyPortName = 'notification_reply';

/// Die Kategorie für die Mitteilungen am Mac (am iPhone registriert sie
/// AppDelegate.swift selbst, damit sie auch beim Start im Hintergrund da ist).
final messageNotificationCategories = [
  DarwinNotificationCategory(
    messageNotificationCategoryId,
    actions: [
      DarwinNotificationAction.text(
        FluffyChatNotificationActions.reply.name,
        'Antworten',
        buttonTitle: 'Senden',
        placeholder: 'Nachricht',
      ),
      DarwinNotificationAction.plain(
        FluffyChatNotificationActions.markAsRead.name,
        'Als gelesen markieren',
      ),
    ],
  ),
];

/// Macht aus dem, was AppDelegate.swift über den Kanal schickt
/// (`action`, `input`, `payload`), die Antwort, die `notificationTap` kennt.
NotificationResponse? notificationResponseFromNative(Object? raw) {
  if (raw is! Map) return null;
  final action = raw['action'];
  final payload = raw['payload'];
  if (action is! String || payload is! String) return null;
  final input = raw['input'];
  return NotificationResponse(
    notificationResponseType:
        NotificationResponseType.selectedNotificationAction,
    actionId: action,
    input: input is String ? input : null,
    payload: payload,
  );
}

/// Schickt die Antwort in den Raum und setzt danach die Lesemarke auf sie,
/// damit der Raum als gelesen gilt.
Future<void> sendReplyFromNotification(Room room, String text) async {
  final eventId = await room.sendTextEvent(
    text,
    parseCommands: false,
    displayPendingEvent: false,
  );
  final readUpTo = eventId ?? room.lastEvent?.eventId;
  if (readUpTo == null) return;
  await room.setReadMarker(
    readUpTo,
    mRead: readUpTo,
    public: AppSettings.sendPublicReadReceipts.value,
  );
}

/// Nachricht an die laufende App: die Aktion als JSON und ein Port, der
/// erfährt, wann sie erledigt ist (`[json, sendPort]`).
(String, SendPort?) parseForwardedAction(Object? message) {
  if (message is List && message.length == 2 && message[1] is SendPort) {
    return (message[0] as String, message[1] as SendPort);
  }
  return (message as String, null);
}

/// In der laufenden App (iPhone): nimmt Aktionen aus der Engine der
/// Mitteilung an und führt sie mit den Clients der App aus.
void listenForNotificationReplies(
  Future<void> Function(NotificationResponse response) handle,
) {
  final port = ReceivePort();
  IsolateNameServer.removePortNameMapping(notificationReplyPortName);
  IsolateNameServer.registerPortWithName(
    port.sendPort,
    notificationReplyPortName,
  );
  port.listen((message) async {
    final (json, done) = parseForwardedAction(message);
    try {
      await handle(NotificationResponseJson.fromJsonString(json));
    } catch (e, s) {
      Logs().w('Aktion aus der Mitteilung fehlgeschlagen', e, s);
    } finally {
      done?.send(null);
    }
  });
}

/// Einstieg der Engine, die AppDelegate.swift für eine Aktion aus einer
/// Push-Mitteilung startet. Holt die Aktionen nacheinander ab, bis keine
/// mehr wartet, und meldet dann `finished`.
@pragma('vm:entry-point')
Future<void> notificationReplyMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  const channel = MethodChannel(_channelName);
  do {
    while (true) {
      final response = notificationResponseFromNative(
        await channel.invokeMethod<Object?>('next'),
      );
      if (response == null) break;
      try {
        await _handleInBackground(response);
      } catch (e, s) {
        Logs().e('Aktion aus der Mitteilung fehlgeschlagen', e, s);
      }
    }
  } while (await channel.invokeMethod<bool>('finished') == true);
}

/// Läuft die App, erledigt sie die Aktion mit ihren Clients (sonst hätten
/// zwei Clients dieselbe Datenbank offen); sonst ein eigener Client wie bei
/// Android (`notificationTapBackground`).
Future<void> _handleInBackground(NotificationResponse response) async {
  final app = IsolateNameServer.lookupPortByName(notificationReplyPortName);
  if (app == null) {
    await notificationTapBackground(response);
    return;
  }
  final done = ReceivePort();
  app.send([response.toJsonString(), done.sendPort]);
  try {
    await done.first.timeout(const Duration(seconds: 25));
  } on TimeoutException {
    Logs().w('Die App hat die Aktion aus der Mitteilung nicht bestätigt');
  } finally {
    done.close();
  }
}
