import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:matrix/matrix.dart' show DelayedEventAction;

/// Reine Logik für „Später senden“: geplante Nachrichten als verzögerte
/// Events des Servers (MSC4140, Synapse `max_event_delay_duration`).
///
/// Der Server hält nur das (verschlüsselte) Event und die Verzögerung; den
/// Klartext merkt sich die App selbst je Verzögerungs-ID
/// ([ScheduledMessage]). Hier steht alles, was ohne Client und Widgets
/// testbar ist: Pfade und Query, Zeitprüfung, Vorschläge, Zusammenführen
/// von Server-Liste und lokalem Speicher.

/// Query-Parameter, mit dem ein normales `PUT …/send/…` zum verzögerten
/// Event wird (Wert in Millisekunden).
const delayQueryParam = 'org.matrix.msc4140.delay';

/// Basis der Verwaltungs-Endpunkte (ohne das `/_matrix`, das
/// `MatrixApi.request` voranstellt).
const delayedEventsPath = '/client/unstable/org.matrix.msc4140/delayed_events';

/// Kürzeste Vorlaufzeit: Was früher raus soll, schickt man besser gleich.
const minScheduleLead = Duration(minutes: 1);

/// Längste Verzögerung, die der eigene Synapse annimmt
/// (`max_event_delay_duration: 365d`).
const maxScheduleDelay = Duration(days: 365);

/// Pfad für `PUT`, das [eventType] mit Transaktions-ID [txnId] verzögert in
/// [roomId] schickt (zusammen mit [scheduledSendQuery]).
String scheduledSendPath(String roomId, String eventType, String txnId) =>
    '/client/v3/rooms/${Uri.encodeComponent(roomId)}'
    '/send/${Uri.encodeComponent(eventType)}/${Uri.encodeComponent(txnId)}';

/// Query für [scheduledSendPath]: die Verzögerung in Millisekunden.
Map<String, String> scheduledSendQuery(Duration delay) => {
  delayQueryParam: delay.inMilliseconds.toString(),
};

/// Pfad für `POST` ohne Körper: [action] (`DelayedEventAction` des SDK,
/// dessen MSC4140-Erweiterung nur verzögerte Zustands-Events senden kann)
/// auf die geplante Nachricht [delayId]; Synapse 1.167 kennt die Pfade je
/// Aktion neben dem älteren `POST …/{delayId}` mit `{"action": …}`.
String delayedEventActionPath(String delayId, DelayedEventAction action) =>
    '$delayedEventsPath/${Uri.encodeComponent(delayId)}/${action.name}';

/// Verzögerung von [now] bis [sendAt].
Duration delayUntil(DateTime sendAt, DateTime now) => sendAt.difference(now);

/// Warum [sendAt] als Sendezeit nicht geht (Hinweis für die Oberfläche),
/// sonst `null`.
String? validateScheduleTime(L10n l10n, DateTime sendAt, DateTime now) {
  final delay = delayUntil(sendAt, now);
  if (delay < minScheduleLead) {
    return l10n.scheduledTooSoon;
  }
  if (delay > maxScheduleDelay) {
    return l10n.scheduledTooFar;
  }
  return null;
}

/// Die Art eines Vorschlags im Menü am Senden-Knopf.
enum SchedulePresetKind { inOneHour, thisEvening, tomorrowMorning }

/// Ein Vorschlag im Menü am Senden-Knopf.
class SchedulePreset {
  final SchedulePresetKind kind;
  final DateTime sendAt;

  const SchedulePreset(this.kind, this.sendAt);

  String label(L10n l10n) => switch (kind) {
    SchedulePresetKind.inOneHour => l10n.scheduledInOneHour,
    SchedulePresetKind.thisEvening => l10n.scheduledTodayAt18,
    SchedulePresetKind.tomorrowMorning => l10n.scheduledTomorrowAt9,
  };

  /// Ob [label] die Uhrzeit schon nennt („Heute um 18:00“); „In einer
  /// Stunde“ nennt sie nicht.
  bool get labelNamesTime => kind != SchedulePresetKind.inOneHour;
}

/// Schnellwahl ab [now]: in einer Stunde, heute Abend um 18 Uhr (wenn das
/// noch mehr als eine Stunde hin ist) und morgen früh um 9 Uhr.
List<SchedulePreset> schedulePresets(DateTime now) {
  final inOneHour = DateTime(
    now.year,
    now.month,
    now.day,
    now.hour + 1,
    now.minute,
  );
  final evening = DateTime(now.year, now.month, now.day, 18);
  final tomorrowMorning = DateTime(now.year, now.month, now.day + 1, 9);
  return [
    SchedulePreset(SchedulePresetKind.inOneHour, inOneHour),
    if (evening.difference(now) > const Duration(hours: 1))
      SchedulePreset(SchedulePresetKind.thisEvening, evening),
    SchedulePreset(SchedulePresetKind.tomorrowMorning, tomorrowMorning),
  ];
}

/// Setzt den Tag aus [date] und die Uhrzeit [hour]:[minute] zusammen.
DateTime combineDateAndTime(DateTime date, int hour, int minute) =>
    DateTime(date.year, date.month, date.day, hour, minute);

String _two(int n) => n.toString().padLeft(2, '0');

/// Sendezeit kurz relativ zu [now], auf Deutsch „heute 18:00“,
/// „morgen 09:00“, sonst „Fr. 19.12. 09:00“ (im nächsten Jahr mit Jahr).
/// Mit [omitToday] heute nur die Uhrzeit („18:00“).
String formatScheduleTime(
  L10n l10n,
  DateTime sendAt,
  DateTime now, {
  bool omitToday = false,
}) {
  final time = '${_two(sendAt.hour)}:${_two(sendAt.minute)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(sendAt.year, sendAt.month, sendAt.day);
  final days = day.difference(today).inHours ~/ 24;
  if (days == 0) return omitToday ? time : l10n.scheduledToday(time);
  if (days == 1) return l10n.scheduledTomorrow(time);
  const weekdays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  final weekday = l10n.scheduledWeekdayShort(weekdays[sendAt.weekday - 1]);
  final dd = _two(sendAt.day);
  final mm = _two(sendAt.month);
  return sendAt.year == now.year
      ? l10n.scheduledDate(weekday, dd, mm, time)
      : l10n.scheduledDateWithYear(weekday, dd, mm, '${sendAt.year}', time);
}

/// Was die App lokal zu einer geplanten Nachricht weiß: der Server kennt
/// nur das verschlüsselte Event.
class ScheduledMessage {
  final String delayId;
  final String roomId;
  final String text;
  final DateTime sendAt;

  /// Antwort auf diese Nachricht (nur zur Anzeige).
  final String? replyToEventId;

  /// `false`, wenn der Server die Nachricht kennt, die App aber keinen Text
  /// dazu hat (auf einem anderen Gerät geplant).
  final bool textKnown;

  const ScheduledMessage({
    required this.delayId,
    required this.roomId,
    required this.text,
    required this.sendAt,
    this.replyToEventId,
    this.textKnown = true,
  });

  Map<String, Object?> toJson() => {
    'delay_id': delayId,
    'room_id': roomId,
    'text': text,
    'send_at': sendAt.millisecondsSinceEpoch,
    if (replyToEventId != null) 'reply_to': replyToEventId,
  };

  static ScheduledMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    final delayId = json['delay_id'];
    final roomId = json['room_id'];
    final text = json['text'];
    final sendAt = json['send_at'];
    if (delayId is! String ||
        roomId is! String ||
        text is! String ||
        sendAt is! int) {
      return null;
    }
    final replyTo = json['reply_to'];
    return ScheduledMessage(
      delayId: delayId,
      roomId: roomId,
      text: text,
      sendAt: DateTime.fromMillisecondsSinceEpoch(sendAt),
      replyToEventId: replyTo is String ? replyTo : null,
    );
  }
}

/// Speicher-Schlüssel der lokalen Texte für das Konto [userId].
String scheduledMessagesStoreKey(String userId) => 'scheduled_messages_$userId';

/// Liest den gespeicherten JSON-Text (Map Verzögerungs-ID → Eintrag).
Map<String, ScheduledMessage> decodeScheduledMessages(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  Object? json;
  try {
    json = jsonDecode(raw);
  } on FormatException {
    return {};
  }
  if (json is! Map) return {};
  return {
    for (final message in json.values.map(ScheduledMessage.fromJson).nonNulls)
      message.delayId: message,
  };
}

String encodeScheduledMessages(Map<String, ScheduledMessage> messages) =>
    jsonEncode({
      for (final entry in messages.entries) entry.key: entry.value.toJson(),
    });

/// Ein verzögertes Event, wie `GET …/delayed_events` es liefert.
class ServerDelayedEvent {
  final String delayId;
  final String roomId;
  final String type;
  final DateTime sendAt;

  const ServerDelayedEvent({
    required this.delayId,
    required this.roomId,
    required this.type,
    required this.sendAt,
  });

  /// Versteht die heutigen Felder (`delay_ms`, `delayed_since_ts`) und die
  /// älteren (`delay`, `running_since`); Zustands-Events (mit `state_key`)
  /// zählen nicht als Nachricht und ergeben `null`.
  static ServerDelayedEvent? fromJson(Object? json) {
    if (json is! Map) return null;
    if (json['state_key'] != null) return null;
    final delayId = json['delay_id'];
    final roomId = json['room_id'];
    final type = json['type'];
    final delay = json['delay_ms'] ?? json['delay'];
    final since = json['delayed_since_ts'] ?? json['running_since'];
    if (delayId is! String ||
        roomId is! String ||
        type is! String ||
        delay is! int ||
        since is! int) {
      return null;
    }
    return ServerDelayedEvent(
      delayId: delayId,
      roomId: roomId,
      type: type,
      sendAt: DateTime.fromMillisecondsSinceEpoch(since + delay),
    );
  }
}

/// Liest die Antwort von `GET …/delayed_events`.
List<ServerDelayedEvent> parseDelayedEvents(Map<String, Object?> json) {
  final list = json['delayed_events'];
  if (list is! List) return const [];
  return list.map(ServerDelayedEvent.fromJson).nonNulls.toList();
}

/// Ergebnis von [mergeScheduledMessages].
class MergedScheduledMessages {
  /// Geplante Nachrichten der gefragten Räume, früheste zuerst.
  final List<ScheduledMessage> messages;

  /// Lokale Einträge, die der Server nicht mehr kennt und deren Zeit vorbei
  /// ist (gesendet oder abgebrochen): aus dem Speicher löschen. Künftige
  /// bleiben, falls die Server-Liste älter ist als ein gerade geplanter
  /// Eintrag.
  final Set<String> staleDelayIds;

  const MergedScheduledMessages(this.messages, this.staleDelayIds);
}

/// Führt die Server-Liste [server] (die Wahrheit, was noch aussteht) mit
/// den lokalen Texten [local] zusammen, beschränkt auf [roomIds]. Die
/// Sendezeit kommt vom Server; Nachrichten ohne lokalen Text erscheinen
/// mit Platzhalter. Nur Nachrichten (`m.room.message`, `m.room.encrypted`).
MergedScheduledMessages mergeScheduledMessages({
  required List<ServerDelayedEvent> server,
  required Map<String, ScheduledMessage> local,
  required Set<String> roomIds,
  required DateTime now,
}) {
  const messageTypes = {'m.room.message', 'm.room.encrypted'};
  final serverIds = {for (final e in server) e.delayId};
  final messages = [
    for (final event in server)
      if (roomIds.contains(event.roomId) && messageTypes.contains(event.type))
        switch (local[event.delayId]) {
          final known? => ScheduledMessage(
            delayId: event.delayId,
            roomId: event.roomId,
            text: known.text,
            sendAt: event.sendAt,
            replyToEventId: known.replyToEventId,
          ),
          null => ScheduledMessage(
            delayId: event.delayId,
            roomId: event.roomId,
            // Den Platzhalter zeigt die Oberfläche (textKnown: false).
            text: '',
            sendAt: event.sendAt,
            textKnown: false,
          ),
        },
  ]..sort((a, b) => a.sendAt.compareTo(b.sendAt));
  return MergedScheduledMessages(messages, {
    for (final id in local.keys)
      if (!serverIds.contains(id) && !local[id]!.sendAt.isAfter(now)) id,
  });
}

/// Inhalt einer geplanten Textnachricht (`m.room.message`, unverschlüsselt;
/// verschlüsselt wird danach wie in `Room.sendEvent`). Antwort und Thread
/// wie das SDK, aber ohne Antwort-Fallback im Text (MSC2781).
Map<String, Object?> buildScheduledTextContent(
  String text, {
  String? replyToEventId,
  String? replyToSenderId,
  String? threadRootEventId,
  String? threadLastEventId,
}) {
  final inReplyTo = replyToEventId ?? threadLastEventId;
  return {
    'msgtype': 'm.text',
    'body': text,
    if (replyToSenderId != null)
      'm.mentions': {
        'user_ids': [replyToSenderId],
      },
    if (threadRootEventId != null)
      'm.relates_to': {
        'rel_type': 'm.thread',
        'event_id': threadRootEventId,
        'is_falling_back': replyToEventId == null,
        if (inReplyTo != null) 'm.in_reply_to': {'event_id': inReplyTo},
      }
    else if (replyToEventId != null)
      'm.relates_to': {
        'm.in_reply_to': {'event_id': replyToEventId},
      },
  };
}
