// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/utils/app_icon_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'app_icon_menu_test',
      database: await MatrixSdkDatabase.init(
        'app_icon_menu_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(
    String id, {
    int count = 0,
    Membership membership = Membership.join,
    int? at,
  }) {
    final r = Room(
      id: RoomId(id),
      client: client,
      notificationCount: count,
      membership: membership,
    );
    if (at != null) {
      r.lastEvent = Event(
        type: EventTypes.Message,
        content: {'msgtype': 'm.text', 'body': 'x'},
        eventId: EventId('\$$id'),
        senderId: UserId('@a:x'),
        originServerTs: DateTime.fromMillisecondsSinceEpoch(at),
        room: r,
      );
    }
    return r;
  }

  test('nur ungelesene Chats und Einladungen, der neueste zuerst', () {
    final list = unreadMenuRooms([
      room('!alt:x', count: 2, at: 1000),
      room('!gelesen:x', at: 5000),
      room('!neu:x', count: 7, at: 3000),
    ]);
    expect(list.map((r) => r.roomId), ['!neu:x', '!alt:x']);
    expect(list.map((r) => r.count), [7, 2]);
  });

  test('Einladung zählt als eins', () {
    final invite = room('!einladung:x', membership: Membership.invite)
      ..setState(
        StrippedStateEvent(
          type: EventTypes.RoomName,
          content: {'name': 'Einladung'},
          senderId: UserId('@a:x'),
          stateKey: '',
        ),
      );
    final list = unreadMenuRooms([invite]);
    expect(list.single.title, 'Einladung');
    expect(list.single.count, 1);
  });
}
