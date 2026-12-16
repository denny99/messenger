import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:fluffychat/person_chat/scheduled_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart' show DelayedEventAction;

void main() {
  final l10n = L10nDe();
  final now = DateTime(2026, 12, 15, 14, 30);

  group('Pfade und Query', () {
    test('verzögertes Senden über den normalen send-Pfad', () {
      expect(
        scheduledSendPath('!abc:example.org', 'm.room.encrypted', 'txn 1'),
        '/client/v3/rooms/!abc%3Aexample.org/send/m.room.encrypted/txn%201',
      );
      expect(scheduledSendQuery(const Duration(minutes: 2)), {
        'org.matrix.msc4140.delay': '120000',
      });
    });

    test('Aktion je Verzögerungs-ID', () {
      expect(
        delayedEventActionPath('syd_abc', DelayedEventAction.send),
        '/client/unstable/org.matrix.msc4140/delayed_events/syd_abc/send',
      );
      expect(
        delayedEventActionPath('a/b', DelayedEventAction.cancel),
        '/client/unstable/org.matrix.msc4140/delayed_events/a%2Fb/cancel',
      );
    });
  });

  group('Zeitprüfung', () {
    test('zu früh, gerade richtig, zu spät', () {
      expect(validateScheduleTime(l10n, now, now), isNotNull);
      expect(
        validateScheduleTime(l10n, now.add(const Duration(seconds: 30)), now),
        isNotNull,
      );
      expect(
        validateScheduleTime(l10n, now.add(const Duration(minutes: 1)), now),
        isNull,
      );
      expect(
        validateScheduleTime(l10n, now.add(const Duration(days: 365)), now),
        isNull,
      );
      expect(
        validateScheduleTime(l10n, now.add(const Duration(days: 366)), now),
        isNotNull,
      );
      expect(
        validateScheduleTime(l10n, now.subtract(const Duration(hours: 1)), now),
        isNotNull,
      );
    });

    test('Vorschläge', () {
      final presets = schedulePresets(now);
      expect(presets.map((p) => p.sendAt), [
        DateTime(2026, 12, 15, 15, 30),
        DateTime(2026, 12, 15, 18),
        DateTime(2026, 12, 16, 9),
      ]);
      // Kurz vor 18 Uhr kein „heute um 18:00“; Monatsende rollt über.
      final late = schedulePresets(DateTime(2026, 12, 31, 17, 30));
      expect(late.map((p) => p.label(l10n)), [
        'In einer Stunde',
        'Morgen um 9:00',
      ]);
      expect(late.last.sendAt, DateTime(2027, 1, 1, 9));
      for (final p in presets) {
        expect(validateScheduleTime(l10n, p.sendAt, now), isNull);
      }
    });

    test('Anzeige', () {
      expect(
        formatScheduleTime(l10n, DateTime(2026, 12, 15, 18), now),
        'heute 18:00',
      );
      expect(
        formatScheduleTime(l10n, DateTime(2026, 12, 16, 9, 5), now),
        'morgen 09:05',
      );
      expect(
        formatScheduleTime(l10n, DateTime(2026, 12, 18, 9), now),
        'Fr. 18.12. 09:00',
      );
      expect(
        formatScheduleTime(l10n, DateTime(2027, 1, 4, 7, 30), now),
        'Mo. 04.01.2027 07:30',
      );
      // Heute ohne „heute“ (Sendeoptionen), auf Englisch mit englischen Tagen.
      expect(
        formatScheduleTime(
          l10n,
          DateTime(2026, 12, 15, 18),
          now,
          omitToday: true,
        ),
        '18:00',
      );
      expect(
        formatScheduleTime(L10nEn(), DateTime(2026, 12, 18, 9), now),
        'Fri 12/18 09:00',
      );
      expect(
        combineDateAndTime(DateTime(2026, 12, 24), 8, 15),
        DateTime(2026, 12, 24, 8, 15),
      );
    });
  });

  group('Server-Liste', () {
    test('heutige und ältere Feldnamen, Zustands-Events fallen weg', () {
      final events = parseDelayedEvents({
        'delayed_events': [
          {
            'delay_id': 'a',
            'room_id': '!r:x',
            'type': 'm.room.encrypted',
            'delay_ms': 60000,
            'delayed_since_ts': 1000,
            'content': {},
          },
          {
            'delay_id': 'b',
            'room_id': '!r:x',
            'type': 'm.room.message',
            'delay': 5000,
            'running_since': 2000,
            'content': {},
          },
          {
            'delay_id': 'c',
            'room_id': '!r:x',
            'type': 'org.matrix.msc3401.call.member',
            'state_key': '@me:x',
            'delay_ms': 1,
            'delayed_since_ts': 1,
          },
          'kaputt',
        ],
      });
      expect(events.map((e) => e.delayId), ['a', 'b']);
      expect(events.first.sendAt, DateTime.fromMillisecondsSinceEpoch(61000));
      expect(events.last.sendAt, DateTime.fromMillisecondsSinceEpoch(7000));
      expect(parseDelayedEvents({}), isEmpty);
    });
  });

  group('Zusammenführen', () {
    ServerDelayedEvent server(
      String id,
      String room,
      DateTime at, [
      String type = 'm.room.encrypted',
    ]) => ServerDelayedEvent(delayId: id, roomId: room, type: type, sendAt: at);
    ScheduledMessage local(String id, String room, DateTime at) =>
        ScheduledMessage(
          delayId: id,
          roomId: room,
          text: 'Text $id',
          sendAt: at,
        );

    test('Text lokal, Zeit vom Server, nur eigene Räume, sortiert', () {
      final later = now.add(const Duration(hours: 2));
      final sooner = now.add(const Duration(hours: 1));
      final merged = mergeScheduledMessages(
        server: [
          server('a', '!eins', later),
          server('b', '!zwei', sooner),
          server('c', '!fremd', sooner),
          server('d', '!eins', sooner, 'm.reaction'),
          server('e', '!eins', later.add(const Duration(minutes: 1))),
        ],
        local: {
          'a': local('a', '!eins', now), // Zeit vom Server gewinnt
          'b': local('b', '!zwei', sooner),
          'weg': local(
            'weg',
            '!eins',
            now.subtract(const Duration(minutes: 1)),
          ),
          'neu': local('neu', '!eins', now.add(const Duration(days: 1))),
        },
        roomIds: {'!eins', '!zwei'},
        now: now,
      );
      expect(merged.messages.map((m) => m.delayId), ['b', 'a', 'e']);
      expect(merged.messages[1].text, 'Text a');
      expect(merged.messages[1].sendAt, later);
      expect(merged.messages[2].textKnown, isFalse);
      // Vorbei und nicht mehr auf dem Server: weg; künftig: bleibt.
      expect(merged.staleDelayIds, {'weg'});
    });
  });

  group('Speicher', () {
    test('hin und zurück, Kaputtes wird übergangen', () {
      final messages = {
        'a': ScheduledMessage(
          delayId: 'a',
          roomId: '!r:x',
          text: 'Hallo',
          sendAt: DateTime(2026, 12, 24, 18),
          replyToEventId: r'$e',
        ),
      };
      final decoded = decodeScheduledMessages(
        encodeScheduledMessages(messages),
      );
      expect(decoded.keys, ['a']);
      expect(decoded['a']!.text, 'Hallo');
      expect(decoded['a']!.sendAt, DateTime(2026, 12, 24, 18));
      expect(decoded['a']!.replyToEventId, r'$e');
      expect(decodeScheduledMessages(null), isEmpty);
      expect(decodeScheduledMessages('kein json'), isEmpty);
      expect(decodeScheduledMessages('{"x": {"delay_id": 1}}'), isEmpty);
      expect(scheduledMessagesStoreKey('@d:x'), 'scheduled_messages_@d:x');
    });
  });

  group('Inhalt', () {
    test('nur Text', () {
      expect(buildScheduledTextContent('Hi'), {
        'msgtype': 'm.text',
        'body': 'Hi',
      });
    });

    test('Antwort erwähnt den Absender', () {
      expect(
        buildScheduledTextContent(
          'Hi',
          replyToEventId: r'$r',
          replyToSenderId: '@a:x',
        ),
        {
          'msgtype': 'm.text',
          'body': 'Hi',
          'm.mentions': {
            'user_ids': ['@a:x'],
          },
          'm.relates_to': {
            'm.in_reply_to': {'event_id': r'$r'},
          },
        },
      );
    });

    test(
      'Thread ohne Antwort fällt auf die letzte Thread-Nachricht zurück',
      () {
        expect(
          buildScheduledTextContent(
            'Hi',
            threadRootEventId: r'$root',
            threadLastEventId: r'$last',
          )['m.relates_to'],
          {
            'rel_type': 'm.thread',
            'event_id': r'$root',
            'is_falling_back': true,
            'm.in_reply_to': {'event_id': r'$last'},
          },
        );
      },
    );
  });
}
