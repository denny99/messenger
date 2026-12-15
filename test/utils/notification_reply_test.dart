// ignore_for_file: depend_on_referenced_packages

import 'dart:isolate';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/notification_reply.dart';
import 'package:fluffychat/utils/notifications/notification_background_handler.dart';
import 'package:fluffychat/utils/notifications/push_helper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Kategorie', () {
    test('Aktionen heißen wie FluffyChatNotificationActions', () async {
      // Mac: upstreams Kategorie; das iPhone registriert dieselben IDs in
      // AppDelegate.swift (NotificationReply).
      final category = messageNotificationCategory(
        await lookupL10n(const Locale('de')),
      );
      expect(category.identifier, messageNotificationCategoryId);
      expect(category.identifier, 'message');
      expect(category.actions.map((a) => a.identifier).take(2), [
        FluffyChatNotificationActions.reply.name,
        FluffyChatNotificationActions.markAsRead.name,
      ]);
      // Antworten mit Eingabefeld, Als gelesen markieren als Knopf.
      expect(category.actions.first.buttonTitle, isNotNull);
      expect(category.actions[1].buttonTitle, isNull);
    });
  });

  group('notificationResponseFromNative', () {
    test('Antwort mit Text', () {
      final response = notificationResponseFromNative({
        'action': 'reply',
        'input': 'Bin gleich da',
        'payload': 'konto|!raum:x|\$event',
      })!;
      expect(
        response.notificationResponseType,
        NotificationResponseType.selectedNotificationAction,
      );
      expect(response.actionId, 'reply');
      expect(response.input, 'Bin gleich da');
      final payload = FluffyChatPushPayload.fromString(response.payload!);
      expect(payload.clientName, 'konto');
      expect(payload.roomId, '!raum:x');
      expect(payload.eventId, '\$event');
    });

    test('Nachricht von Siri ohne Event', () {
      // AppDelegate.swift (SiriMessageHandler) kennt nicht immer ein Event.
      final response = notificationResponseFromNative({
        'action': 'reply',
        'input': 'Bin unterwegs',
        'payload': 'konto|!raum:x|',
      })!;
      final payload = FluffyChatPushPayload.fromString(response.payload!);
      expect(payload.clientName, 'konto');
      expect(payload.roomId, '!raum:x');
      expect(payload.eventId, isNull);
      expect(payload.toString(), 'konto|!raum:x|');
      final back = NotificationResponseJson.fromJsonString(
        response.toJsonString(),
      );
      expect(back.input, 'Bin unterwegs');
      expect(back.payload, 'konto|!raum:x|');
    });

    test('Als gelesen markieren ohne Text', () {
      final response = notificationResponseFromNative({
        'action': 'markAsRead',
        'payload': 'konto|!raum:x|\$event',
      })!;
      expect(response.actionId, 'markAsRead');
      expect(response.input, isNull);
    });

    test('nichts mehr in der Warteschlange', () {
      expect(notificationResponseFromNative(null), isNull);
      expect(notificationResponseFromNative({'action': 'reply'}), isNull);
    });

    test('übersteht den Weg als JSON zur laufenden App', () {
      final response = notificationResponseFromNative({
        'action': 'reply',
        'input': 'Hallo',
        'payload': 'konto|!raum:x|\$event',
      })!;
      final back = NotificationResponseJson.fromJsonString(
        response.toJsonString(),
      );
      expect(back.actionId, 'reply');
      expect(back.input, 'Hallo');
      expect(back.payload, response.payload);
      expect(
        back.notificationResponseType,
        NotificationResponseType.selectedNotificationAction,
      );
    });
  });

  test('parseForwardedAction: mit und ohne Port', () {
    final port = ReceivePort();
    addTearDown(port.close);
    final (json, done) = parseForwardedAction(['{}', port.sendPort]);
    expect(json, '{}');
    expect(done, port.sendPort);
    final (plain, none) = parseForwardedAction('{"a":1}');
    expect(plain, '{"a":1}');
    expect(none, isNull);
  });
}
