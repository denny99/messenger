import 'dart:convert';
import 'dart:ui' show AppLifecycleState;

import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';

/// Messenger: Push auf iOS ohne Firebase. Der APNs-Gerätetoken kommt über
/// den Kanal `com.deltastone.chat/apns` (ios/Runner/AppDelegate.swift) und
/// wird als Pusher bei Synapse angemeldet; Synapse schickt an den eigenen
/// Sygnal (Gateway-URL in den Einstellungen), der an Apple.
abstract final class ApnsPush {
  static const _channel = MethodChannel('com.deltastone.chat/apns');

  /// Der Gerätetoken als pushkey für Sygnal: iOS liefert ihn als Hex,
  /// Sygnal erwartet Base64 (siehe [apnsPushkey]).
  static Future<String?> token() async {
    final hex = await _channel
        .invokeMethod<String>('getToken')
        .timeout(const Duration(seconds: 30));
    return hex == null ? null : apnsPushkey(hex);
  }

  /// Ob der Token für die Sandbox gilt (Installation aus Xcode mit
  /// Entwicklungsprofil) statt für Produktion (App Store, TestFlight).
  static Future<bool> isSandbox() async =>
      await _channel.invokeMethod<String>('environment') == 'development';

  /// Fragt einmal, ob Siri Nachrichten vorlesen (auch in CarPlay) und
  /// Antworten senden darf. iOS zeigt die Frage nur, solange sie noch nicht
  /// beantwortet ist; danach kommt sofort der gespeicherte Stand zurück.
  static Future<bool> requestSiri() async =>
      await _channel.invokeMethod<bool>('requestSiri') ?? false;

  /// Öffnet die Mitteilungs-Einstellungen dieser App in iOS. Dort lassen sich
  /// „Mitteilungen ankündigen“ (Siri liest vor, CarPlay, AirPods) einschalten;
  /// eine App darf das nicht selbst.
  static Future<bool> openNotificationSettings() async =>
      await _channel.invokeMethod<bool>('openNotificationSettings') ?? false;

  /// Zuordnung Geist → Person für Siri in die App Group
  /// (lib/utils/siri_persons.dart, SiriConversations.swift).
  static Future<void> setSiriPersons(
    Map<String, Map<String, String>> mapping,
  ) => _channel.invokeMethod<void>('setSiriPersons', mapping);

  /// Eine gesendete Nachricht als Spende für die Vorschläge im
  /// Teilen-Fenster und für Siri (lib/utils/share_suggestions.dart).
  static Future<bool> donateConversation(Map<String, Object?> donation) async =>
      await _channel.invokeMethod<bool>('donateConversation', donation) ??
      false;

  /// Löscht die Spenden dieser Unterhaltungen (verlassene Chats).
  static Future<void> forgetConversations(List<String> conversations) =>
      _channel.invokeMethod<void>('forgetConversations', conversations);

  /// Die Unterhaltung des Vorschlags, über den eben geteilt wurde; nur
  /// einmal, null beim Teilen ohne Vorschlag.
  static Future<String?> takeSharedConversation() =>
      _channel.invokeMethod<String>('takeSharedConversation');

  /// Push-Mitteilungen im Vordergrund: iOS fragt die App
  /// (`NotificationCenterDelegate` in ios/Runner/AppDelegate.swift), ob die
  /// Mitteilung zu `roomId` erscheinen soll, und zeigt sie bei `true`.
  /// Antwortet die App nicht binnen 2 s, erscheint sie.
  static void answerForegroundPushes(bool Function(String roomId) show) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'shouldPresent') throw MissingPluginException();
      final roomId = call.arguments;
      return roomId is String ? show(roomId) : true;
    });
  }
}

/// Ob eine Push-Mitteilung im Vordergrund erscheint: immer, außer für einen
/// Raum des gerade offenen Chats, solange die App wirklich vorne ist (wie
/// `showLocalNotification` am Mac).
bool showPushInForeground(
  String roomId, {
  required Set<String> activeRoomIds,
  required AppLifecycleState? lifecycle,
}) => lifecycle != AppLifecycleState.resumed || !activeRoomIds.contains(roomId);

/// Macht aus dem Hex-Token von iOS den pushkey, den Sygnal versteht. Sygnal
/// dekodiert ihn mit `base64.b64decode(pushkey).hex()`; ein Hex-Text als
/// pushkey wird dabei zu einem falschen, 48 Byte langen Token, den Apple mit
/// `BadDeviceToken` ablehnt (und Synapse löscht danach den Pusher).
String apnsPushkey(String hexToken) {
  final hex = hexToken.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  final bytes = [
    for (var i = 0; i + 1 < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  return base64.encode(bytes);
}

/// Die App-ID des Pushers. Sygnal wählt an ihr Zertifikat und Umgebung:
/// `com.deltastone.chat-dev.*` für Produktion,
/// `com.deltastone.chat-dev-sandbox.*` für die Sandbox. Höchstens 64 Zeichen
/// (Spec).
String pusherAppId(String? deviceId, {bool sandbox = false}) {
  final base = sandbox
      ? '${AppConfig.pushNotificationsAppId}-sandbox'
      : AppConfig.pushNotificationsAppId;
  final id = '$base.$deviceId';
  return id.length > 64 ? id.substring(0, 64) : id;
}

/// Was Sygnal unverändert an Apple gibt, ergänzt um `room_id`, `event_id`
/// und `unread_count`. Ohne `aps.alert` zeigt iOS nichts; den Text setzt die
/// Notification Service Extension (`mutable-content`), die über
/// `client_name` die Datenbank des Kontos findet.
Map<String, Object> apnsDefaultPayload(L10n l10n, String clientName) => {
  'aps': {
    'mutable-content': 1,
    'sound': 'default',
    'alert': {'title': AppConfig.appName, 'body': l10n.apnsNewMessage},
  },
  'client_name': clientName,
};
