import 'dart:convert';

import 'package:fluffychat/utils/stale_last_events.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'test_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Client client;
  final editTime = DateTime.fromMillisecondsSinceEpoch(1797000000000);

  setUpAll(() async {
    client = await prepareTestClient(loggedIn: true);
    client.backgroundSync = false;
  });

  Map<String, Object?> message(
    String id,
    int ts, {
    String? edits,
    String type = EventTypes.Message,
  }) => {
    'type': type,
    'event_id': id,
    'room_id': '!room:example.com',
    'sender': '@example:example.org',
    'origin_server_ts': ts,
    'content': {
      'msgtype': MessageTypes.Text,
      'body': edits == null ? 'text $id' : '* edited',
      if (edits != null) ...{
        'm.new_content': {'msgtype': MessageTypes.Text, 'body': 'edited'},
        'm.relates_to': {'rel_type': RelationshipTypes.edit, 'event_id': edits},
      },
    },
  };

  /// A joined room whose last event is [edit] and whose server history,
  /// newest first, is [history].
  Room roomWith(
    String id,
    Map<String, Object?> edit,
    List<Map<String, Object?>> history,
  ) {
    final room = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
    );
    client.rooms.add(room);
    // ignore: invalid_use_of_internal_member
    room.lastEvent = Event.fromJson(edit, room);
    final filter = jsonEncode(
      StateFilter(types: client.roomPreviewLastEvents.toList()).toJson(),
    );
    FakeMatrixApi.currentApi!.api['GET']!['/client/v3/rooms/'
        '${Uri.encodeComponent(id)}/messages?dir=b&limit=50'
        '&filter=${Uri.encodeQueryComponent(filter)}'] = (_) => {
      'start': 't1',
      'chunk': history,
    };
    return room;
  }

  Future<void> repaired(Room room) async {
    StaleLastEvents.watch(client);
    for (
      var i = 0;
      i < 100 && room.lastEvent!.originServerTs == editTime;
      i++
    ) {
      await Future.delayed(const Duration(milliseconds: 20));
    }
  }

  test('an edit of the newest message keeps its content and that message\'s '
      'time', () async {
    final edit = message(
      r'$edit1',
      editTime.millisecondsSinceEpoch,
      edits: r'$newest1',
    );
    final room = roomWith('!a:example.com', edit, [
      edit,
      message(r'$newest1', 1700000000000),
      message(r'$older1', 1600000000000),
    ]);

    await repaired(room);

    expect(room.lastEvent!.eventId, r'$edit1');
    expect(room.lastEvent!.body, '* edited');
    expect(room.latestEventReceivedTime.millisecondsSinceEpoch, 1700000000000);
  });

  test('an edit of an older message gives way to the newest message', () async {
    final edit = message(
      r'$edit2',
      editTime.millisecondsSinceEpoch,
      edits: r'$older2',
    );
    final room = roomWith('!b:example.com', edit, [
      edit,
      message(r'$newest2', 1700000000000),
      message(r'$older2', 1600000000000),
    ]);

    await repaired(room);

    expect(room.lastEvent!.eventId, r'$newest2');
    expect(room.latestEventReceivedTime.millisecondsSinceEpoch, 1700000000000);
  });

  Map<String, Object?> encrypted(String id, int ts, {String session = 's1'}) =>
      {
        'type': EventTypes.Encrypted,
        'event_id': id,
        'room_id': '!room:example.com',
        'sender': '@example:example.org',
        'origin_server_ts': ts,
        'content': {
          'algorithm': AlgorithmTypes.megolmV1AesSha2,
          'ciphertext': 'AwgA',
          'device_id': 'DEVICE',
          'sender_key': 'sender',
          'session_id': session,
        },
      };

  group('preview selection', () {
    late Room room;
    final types = {EventTypes.Message, EventTypes.Encrypted};
    Event ev(Map<String, Object?> json) => Event.fromJson(json, room);

    setUp(() {
      room = Room(id: RoomId('!pure:example.com'), client: client);
    });

    test('kinds of previews', () {
      expect(StaleLastEvents.previewKind(null, types), PreviewKind.none);
      expect(
        StaleLastEvents.previewKind(ev(message(r'$m', 1)), types),
        PreviewKind.readable,
      );
      expect(
        StaleLastEvents.previewKind(ev(encrypted(r'$e', 1)), types),
        PreviewKind.undecryptable,
      );
      expect(
        StaleLastEvents.previewKind(
          ev(message(r'$r', 1, type: EventTypes.Reaction)),
          types,
        ),
        PreviewKind.hidden,
      );
      expect(
        StaleLastEvents.previewKind(
          ev(message(r'$v', 1, type: 'com.deltastone.viewing_chat')),
          {...types, 'com.deltastone.viewing_chat'},
        ),
        PreviewKind.hidden,
      );
    });

    test('newest usable skips undecryptable, hidden, edits and newer', () {
      final events = [
        ev(message(r'$future', 500)),
        ev(encrypted(r'$enc', 400)),
        ev(message(r'$reaction', 300, type: EventTypes.Reaction)),
        ev(message(r'$edit', 250, edits: r'$old')),
        ev(message(r'$readable', 200)),
        ev(message(r'$old', 100)),
      ];
      final picked = StaleLastEvents.newestUsable(
        events,
        types,
        notAfter: DateTime.fromMillisecondsSinceEpoch(400),
      );
      expect(picked?.eventId, r'$readable');
      expect(
        StaleLastEvents.newestUsable(
          events.take(4),
          types,
          notAfter: DateTime.fromMillisecondsSinceEpoch(400),
        ),
        isNull,
      );
    });

    test('undecryptable previews are replaced only after the grace', () {
      final event = ev(encrypted(r'$enc', 1000000));
      final sent = DateTime.fromMillisecondsSinceEpoch(1000000);
      expect(
        StaleLastEvents.needsReplacement(
          event,
          types,
          now: sent.add(const Duration(seconds: 5)),
        ),
        isFalse,
      );
      expect(
        StaleLastEvents.needsReplacement(
          event,
          types,
          now: sent.add(StaleLastEvents.undecryptableGrace),
        ),
        isTrue,
      );
      expect(
        StaleLastEvents.needsReplacement(
          ev(message(r'$r', 1, type: EventTypes.Reaction)),
          types,
        ),
        isTrue,
      );
      expect(
        StaleLastEvents.needsReplacement(ev(message(r'$m', 1)), types),
        isFalse,
      );
    });
  });

  test('an undecryptable last event gives way to the newest readable '
      'message', () async {
    const oldTs = 1700000000000;
    final enc = encrypted(r'$enc5', oldTs + 2000, session: 'unknown');
    final room = roomWith('!e:example.com', enc, [
      enc,
      message(r'$reaction5', oldTs + 1000, type: EventTypes.Reaction),
      message(r'$readable5', oldTs),
    ]);

    StaleLastEvents.watch(client);
    for (var i = 0; i < 100 && room.lastEvent!.eventId == r'$enc5'; i++) {
      await Future.delayed(const Duration(milliseconds: 20));
    }

    expect(room.lastEvent!.eventId, r'$readable5');
    expect(
      room.lastEvent!.unsigned?['com.deltastone.preview_skipped'],
      containsPair('sessions', ['unknown']),
    );
  });
}
