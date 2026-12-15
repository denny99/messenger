// ignore_for_file: depend_on_referenced_packages

import 'dart:isolate';

import 'package:fluffychat/utils/notification_background_handler.dart';
import 'package:fluffychat/utils/notification_reply.dart';
import 'package:fluffychat/utils/push_helper.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Kategorie', () {
    test('Aktionen heißen wie FluffyChatNotificationActions', () {
      final category = messageNotificationCategories.single;
      expect(category.identifier, messageNotificationCategoryId);
      // Dieselben IDs prüft AppDelegate.swift (NotificationReply).
      expect(category.identifier, 'message');
      expect(category.actions.map((a) => a.identifier), [
        FluffyChatNotificationActions.reply.name,
        FluffyChatNotificationActions.markAsRead.name,
      ]);
      // Antworten mit Eingabefeld, Als gelesen markieren als Knopf.
      expect(category.actions.first.buttonTitle, 'Senden');
      expect(category.actions.last.buttonTitle, isNull);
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
