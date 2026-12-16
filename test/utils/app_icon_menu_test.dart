// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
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

  test('Archivierte Chats zählen nicht, wie in der Chatliste', () {
    final archived = room('!archiv:x', count: 3, at: 4000)
      ..roomAccountData['m.tag'] = BasicEvent(
        type: 'm.tag',
        content: {
          'tags': {'u.Archiv': <String, Object?>{}},
        },
      );
    final list = unreadMenuRooms([archived, room('!neu:x', count: 1, at: 1)]);
    expect(list.map((r) => r.roomId), ['!neu:x']);
  });

  test('Stumme Chats zählen nur mit Erwähnung', () {
    PushRuleState? state;
    Room muted(String id, {int highlight = 0}) {
      final r = room(id, count: 7, at: 2000);
      r.highlightCount = highlight;
      return r;
    }

    // Raum-Regel „nur Erwähnungen“ (dont_notify) für beide Räume.
    client.accountData['m.push_rules'] = BasicEvent(
      type: 'm.push_rules',
      content: {
        'global': {
          'room': [
            for (final id in ['!stumm:x', '!erwaehnt:x'])
              {'rule_id': id, 'default': false, 'enabled': true, 'actions': []},
          ],
        },
      },
    );
    final quiet = muted('!stumm:x');
    state = quiet.pushRuleState;
    expect(state, isNot(PushRuleState.notify));
    final list = unreadMenuRooms([
      quiet,
      muted('!erwaehnt:x', highlight: 1),
      room('!laut:x', count: 1, at: 1),
    ]);
    expect(list.map((r) => r.roomId), ['!erwaehnt:x', '!laut:x']);
    client.accountData.remove('m.push_rules');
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
  test('Menü-Texte für die native Seite in der Sprache der App', () {
    const rooms = [
      AppIconMenuRoom('!a:x', 'Anna', 1),
      AppIconMenuRoom('!b:x', 'Ben', 3),
    ];
    final de = menuArguments(L10nDe(), rooms, dockMaxRooms: 1);
    final deRooms = de['rooms']! as List<Map<String, Object>>;
    expect(deRooms.map((r) => r['subtitle']), ['1 ungelesen', '3 ungelesen']);
    expect(deRooms.first['id'], '!a:x');
    expect(de['labels'], {
      'readAll': 'Alles als gelesen markieren',
      'readAllShort': 'Alles gelesen',
      'unreadChats': '2 ungelesene Chats',
      'unread': 'Ungelesen',
      'more': '… und 1 weiterer',
      'openWindow': 'Fenster öffnen',
      'quit': 'Beenden',
    });
    final en = menuArguments(L10nEn(), rooms, dockMaxRooms: 15);
    final labels = en['labels']! as Map<String, String>;
    expect(labels['readAll'], 'Mark all as read');
    expect(labels['unreadChats'], '2 unread chats');
    expect(labels.containsKey('more'), isFalse);
    expect(labels['quit'], 'Quit');
  });
}
