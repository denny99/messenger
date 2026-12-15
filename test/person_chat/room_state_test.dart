// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/person_chat/room_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'room_state_test',
      database: await MatrixSdkDatabase.init(
        'room_state_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(String id, {Membership membership = Membership.join}) =>
      Room(id: RoomId(id), client: client, membership: membership);

  group('Leiste je Raum-Zustand', () {
    test('beigetreten: keine', () {
      expect(roomStateBannerOf(room('!a:x')), RoomStateBanner.none);
    });

    test('Einladung, verlassen, ausgeschlossen', () {
      expect(
        roomStateBannerOf(room('!b:x', membership: Membership.invite)),
        RoomStateBanner.invite,
      );
      expect(
        roomStateBannerOf(room('!c:x', membership: Membership.leave)),
        RoomStateBanner.archived,
      );
      expect(
        roomStateBannerOf(room('!d:x', membership: Membership.ban)),
        RoomStateBanner.archived,
      );
    });

    test('ersetzter Raum: zum neuen, aber nicht, wenn schon verlassen', () {
      StrippedStateEvent tombstone() => StrippedStateEvent(
        type: EventTypes.RoomTombstone,
        content: {'body': 'umgezogen', 'replacement_room': '!neu:x'},
        senderId: UserId('@a:x'),
        stateKey: '',
      );
      final joined = room('!e:x')..setState(tombstone());
      expect(roomStateBannerOf(joined), RoomStateBanner.upgraded);
      final left = room('!f:x', membership: Membership.leave)
        ..setState(tombstone());
      expect(roomStateBannerOf(left), RoomStateBanner.archived);
    });

    test('Eingabefeld: weg bei Einladung und Archiv, sonst nur ohne '
        'anderen Kanal', () {
      for (final onlyRoom in [true, false]) {
        expect(
          roomStateHidesComposer(RoomStateBanner.none, onlyRoom: onlyRoom),
          isFalse,
        );
        expect(
          roomStateHidesComposer(RoomStateBanner.invite, onlyRoom: onlyRoom),
          isTrue,
        );
        expect(
          roomStateHidesComposer(RoomStateBanner.archived, onlyRoom: onlyRoom),
          isTrue,
        );
        for (final banner in [
          RoomStateBanner.upgraded,
          RoomStateBanner.abandonedDm,
        ]) {
          expect(roomStateHidesComposer(banner, onlyRoom: onlyRoom), onlyRoom);
        }
      }
    });
  });

  group('Threads', () {
    late Room r;
    late List<Event> events;

    Event message(String id, int at, {String? threadRoot}) => Event(
      type: EventTypes.Message,
      content: {
        'msgtype': 'm.text',
        'body': id,
        if (threadRoot != null)
          'm.relates_to': {'rel_type': 'm.thread', 'event_id': threadRoot},
      },
      eventId: EventId(id),
      senderId: UserId('@a:x'),
      originServerTs: DateTime.fromMillisecondsSinceEpoch(at),
      room: r,
    );

    setUp(() {
      r = room('!t:x');
      // Neueste zuerst, wie in Timeline.events.
      events = [
        message('\$antwort2', 5, threadRoot: '\$wurzel'),
        message('\$sonst', 4),
        message('\$antwort1', 3, threadRoot: '\$wurzel'),
        message('\$wurzel', 2),
        message('\$alt', 1),
      ];
    });

    List<String> ids(List<Event> events) =>
        events.map((e) => e.eventId).toList();

    test('ohne Thread: Antworten im Thread fehlen im Verlauf', () {
      expect(ids(personChatVisibleEvents('!t:x', events, null)), [
        '\$sonst',
        '\$wurzel',
        '\$alt',
      ]);
    });

    test('im Thread: nur Wurzel und Antworten, andere Räume leer', () {
      const thread = PersonChatThread('!t:x', '\$wurzel');
      expect(ids(personChatVisibleEvents('!t:x', events, thread)), [
        '\$antwort2',
        '\$antwort1',
        '\$wurzel',
      ]);
      expect(personChatVisibleEvents('!anders:x', events, thread), isEmpty);
    });

    test('letzte Nachricht im Thread, ohne Antworten die Wurzel', () {
      expect(threadLastEventIdOf(events, '\$wurzel'), '\$antwort2');
      expect(threadLastEventIdOf(events, '\$alt'), '\$alt');
    });
  });

  test('Details-Spalte: gewählter Raum, sonst Kanal, nur beigetreten', () {
    final a = room('!da:x');
    final b = room('!db:x');
    final left = room('!dl:x', membership: Membership.leave);
    expect(detailsColumnRoom(shown: false, chosen: a, channel: b), isNull);
    expect(detailsColumnRoom(shown: true, chosen: a, channel: b), a);
    expect(detailsColumnRoom(shown: true, chosen: null, channel: b), b);
    expect(detailsColumnRoom(shown: true, chosen: null, channel: left), isNull);
  });
}
