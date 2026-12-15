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

  Map<String, Object?> message(String id, int ts, {String? edits}) => {
    'type': EventTypes.Message,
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
    room.lastEvent = Event.fromJson(edit, room);
    final filter = jsonEncode(
      StateFilter(types: client.roomPreviewLastEvents.toList()).toJson(),
    );
    FakeMatrixApi.currentApi!.api['GET']!['/client/v3/rooms/'
        '${Uri.encodeComponent(id)}/messages?dir=b&limit=20'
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
}
