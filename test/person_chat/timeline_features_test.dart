// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/person_chat/timeline_features.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime t(int minute) => DateTime(2026, 12, 1, 12, minute);

UnreadItem item(String roomId, int minute, {bool own = false}) =>
    (roomId: roomId, time: t(minute), own: own);

void main() {
  group('unreadPosition', () {
    test('#3697: Linie an der Lesemarke, nicht unter einer Thread-Wurzel', () {
      // Neueste zuerst: die Wurzel eines Threads mit neuer Antwort steht oben,
      // darunter neue Nachrichten A–D; gelesen bis „alt“ (Minute 0). Die
      // Thread-Antwort selbst steht nicht im Verlauf.
      final items = [
        item('!a', 5), // Wurzel
        item('!a', 4), // D
        item('!a', 3), // C
        item('!a', 2), // B
        item('!a', 1), // A
        item('!a', 0), // alt
      ];
      final position = unreadPosition(items, {'!a': t(0)});
      expect(position.oldestUnread, 4);
      expect(position.markerIndex(items.length), 5);
    });

    test('nichts ungelesen', () {
      final position = unreadPosition([item('!a', 3), item('!b', 2)], {});
      expect(position.oldestUnread, isNull);
      expect(position.complete, isTrue);
      expect(position.markerIndex(2), isNull);
    });

    test('Linie vor der ältesten ungelesenen über alle Räume', () {
      // Neueste zuerst: a5 b4 a3 b2 a1
      final items = [
        item('!a', 5),
        item('!b', 4),
        item('!a', 3),
        item('!b', 2),
        item('!a', 1),
      ];
      // In a ist bis 3 gelesen, in b bis 2: ungelesen sind a5 und b4.
      final position = unreadPosition(items, {'!a': t(3), '!b': t(2)});
      expect(position.oldestUnread, 1);
      expect(position.complete, isTrue);
      // Die Linie steht unter a3, dem nächstälteren Eintrag.
      expect(position.markerIndex(items.length), 2);
    });

    test('ein gelesener Raum zählt nicht, eigene Nachrichten auch nicht', () {
      final items = [
        item('!a', 6, own: true),
        item('!b', 5),
        item('!a', 4),
        item('!a', 3),
      ];
      // b ist gelesen (nicht in der Karte), a bis 3.
      final position = unreadPosition(items, {'!a': t(3)});
      expect(position.oldestUnread, 2);
      expect(position.markerIndex(items.length), 3);
    });

    test('Lesemarke noch nicht geladen: unvollständig, keine Linie', () {
      final items = [item('!a', 5), item('!b', 4), item('!a', 3)];
      final position = unreadPosition(items, {'!a': null, '!b': t(1)});
      expect(position.complete, isFalse);
      expect(position.oldestUnread, 2);
      expect(position.markerIndex(items.length), isNull);
    });

    test('alles Geladene ungelesen: keine Linie unter dem Ende', () {
      final items = [item('!a', 5), item('!a', 4)];
      final position = unreadPosition(items, {'!a': t(1)});
      expect(position.oldestUnread, 1);
      expect(position.markerIndex(items.length), isNull);
    });
  });

  group('collapseState', () {
    test('das neueste einer Statusfolge lässt aufklappen', () {
      final state = collapseState(
        isState: true,
        newerIsState: false,
        olderIsState: true,
        expanded: false,
      );
      expect(state.canExpand, isTrue);
      expect(state.isCollapsed, isFalse);
    });

    test('ältere der Folge sind zu, bis aufgeklappt', () {
      expect(
        collapseState(
          isState: true,
          newerIsState: true,
          olderIsState: null,
          expanded: false,
        ).isCollapsed,
        isTrue,
      );
      expect(
        collapseState(
          isState: true,
          newerIsState: true,
          olderIsState: true,
          expanded: true,
        ).isCollapsed,
        isFalse,
      );
    });

    test('Nachrichten klappen nie', () {
      final state = collapseState(
        isState: false,
        newerIsState: true,
        olderIsState: true,
        expanded: false,
      );
      expect(state.canExpand, isFalse);
      expect(state.isCollapsed, isFalse);
    });
  });

  test('gesehen von: neueste eigene Nachricht je Raum', () {
    final ids = latestOwnEventIds([
      (roomId: '!a', eventId: r'$1', own: false, isState: false),
      (roomId: '!a', eventId: r'$2', own: true, isState: true),
      (roomId: '!a', eventId: r'$3', own: true, isState: false),
      (roomId: '!b', eventId: r'$4', own: true, isState: false),
      (roomId: '!a', eventId: r'$5', own: true, isState: false),
    ]);
    expect(ids, {r'$3', r'$4'});
  });

  test('Sprungziele nur mit Ereignis-ID', () {
    expect(isJumpableEventId(r'$abc:example.org'), isTrue);
    expect(isJumpableEventId(r'$abcdefghijklmnop'), isTrue);
    expect(isJumpableEventId('!raum:example.org'), isFalse);
    expect(isJumpableEventId('transaktion'), isFalse);
  });

  group('isShownInPersonChat', () {
    late Client client;
    setUpAll(() async {
      // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
      client = Client(
        'timeline_features_test',
        database: await MatrixSdkDatabase.init(
          'timeline_features_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    Event event(String type) => Event(
      type: type,
      content: const {},
      eventId: EventId(r'$e'),
      senderId: UserId('@a:x'),
      originServerTs: t(0),
      room: Room(id: RoomId('!r:x'), client: client),
    );

    test('Nachrichten, Statusereignisse und Verschlüsseltes ja', () {
      expect(isShownInPersonChat(event(EventTypes.Message)), isTrue);
      expect(isShownInPersonChat(event(EventTypes.Encrypted)), isTrue);
      expect(isShownInPersonChat(event(EventTypes.RoomMember)), isTrue);
    });

    test('Anrufsignale nein', () {
      expect(isShownInPersonChat(event(EventTypes.CallInvite)), isFalse);
    });
  });
}
