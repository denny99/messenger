// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/pages/chat_list/space_filter_chips.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUp(() async {
    client = Client(
      'space_order_test',
      database: await MatrixSdkDatabase.init(
        'space_order_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room space(String id, {String? order, List<String> children = const []}) {
    final room = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
      roomAccountData: {
        if (order != null)
          'org.matrix.msc3230.space_order': BasicEvent(
            type: 'org.matrix.msc3230.space_order',
            content: {'order': order},
          ),
      },
    );
    void state(String type, String key, Map<String, Object?> content) =>
        room.setState(
          StrippedStateEvent(
            type: type,
            content: content,
            senderId: UserId('@a:x'),
            stateKey: key,
          ),
        );
    state(EventTypes.RoomCreate, '', {'type': 'm.space'});
    for (final child in children) {
      state(EventTypes.SpaceChild, child, {
        'via': ['x'],
      });
    }
    client.rooms.add(room);
    return room;
  }

  test('Spaces mit Reihenfolge zuerst, die übrigen wie bisher', () {
    space('!ohne1:x');
    space('!b:x', order: 'b');
    space('!ohne2:x');
    space('!a:x', order: 'a');
    expect(topLevelSpaces(client).map((s) => s.id), [
      '!a:x',
      '!b:x',
      '!ohne1:x',
      '!ohne2:x',
    ]);
  });

  test('Nimmt der Server die Reihenfolge nicht an, bleibt die alte', () async {
    final a = space('!a:x', order: 'a');
    final b = space('!b:x', order: 'b');
    final neu = space('!neu:x');
    // Nicht angemeldet: das Speichern schlägt fehl.
    await expectLater(saveSpaceOrder([neu, b, a]), throwsA(anything));
    expect(topLevelSpaces(client), [a, b, neu]);
  });

  test('Ordner zählt die Chats seiner Unter-Spaces, auch bei Zyklen', () {
    final folder = space('!ordner:x', children: ['!steam:x', '!direkt:x']);
    space('!steam:x', children: ['!chat:x', '!ordner:x']);
    expect(
      roomsInSpace(folder),
      containsAll(['!steam:x', '!direkt:x', '!chat:x']),
    );
  });
}
