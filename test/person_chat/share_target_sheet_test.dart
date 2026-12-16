// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/person_chat/share_target_sheet.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Für die Bilder (MxcImage) ohne echte App, wie in new_person_chat_test.
class _FakeMatrix extends MatrixState {
  final Client fake;
  final SharedPreferences fakeStore;
  _FakeMatrix(this.fake, this.fakeStore);
  @override
  Client get client => fake;
  @override
  SharedPreferences get store => fakeStore;
}

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac, wie test/person_chat/person_chat_index_test.dart.
    client = Client(
      'share_target_test',
      database: await MatrixSdkDatabase.init(
        'share_target_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(String id, List<String> heroes, {int? ts, String? name}) {
    final room = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
      summary: RoomSummary.fromJson({
        'm.heroes': heroes,
        'm.joined_member_count': heroes.length + 1,
      }),
    );
    if (name != null) {
      room.setState(
        Event.fromJson({
          'type': EventTypes.RoomName,
          'event_id': '\$name$id',
          'room_id': id,
          'sender': heroes.first,
          'state_key': '',
          'origin_server_ts': 0,
          'content': {'name': name},
        }, room),
      );
    }
    if (ts != null) {
      room.lastEvent = Event.fromJson({
        'type': EventTypes.Message,
        'event_id': '\$$id',
        'room_id': id,
        'sender': heroes.first,
        'origin_server_ts': ts,
        'content': {'msgtype': MessageTypes.Text, 'body': 'Hallo'},
      }, room);
    }
    return room;
  }

  ContactPerson person(String name, List<Room> rooms, {String? email}) {
    final p = ContactPerson.fromEntry(
      ContactBookEntry(
        id: name,
        displayName: name,
        phones: const [],
        emails: [?email],
      ),
    );
    for (final r in rooms) {
      p.chats.add(ContactChat.fromRoom(r)!);
    }
    return p;
  }

  late Room whatsapp;
  late Room signal;
  late Room group;
  late Room bernd;
  late PersonChatIndex index;

  setUp(() {
    whatsapp = room('!wa:x', ['@whatsapp_4917:x'], ts: 1000);
    signal = room('!signal:x', ['@signal_abc:x'], ts: 2000);
    group = room(
      '!gruppe:x',
      ['@whatsapp_1:x', '@whatsapp_2:x', '@whatsapp_3:x'],
      ts: 500,
      name: 'Wandergruppe',
    );
    bernd = room('!bernd:x', ['@whatsapp_4930:x']);
    index = PersonChatIndex.of(
      ContactIndex([
        person('Anna Adler', [whatsapp, signal], email: 'anna@example.org'),
        person('Bernd Berg', [bernd]),
      ], const []),
      rooms: [whatsapp, signal, group, bernd],
    );
  });

  test('Eine Zeile je Person und Gruppe, neueste zuerst, leere am Ende', () {
    final targets = shareTargets(index);
    expect(targets.map((t) => t.chat.name), [
      'Anna Adler',
      'Wandergruppe',
      'Bernd Berg',
    ]);
    // Anna auf dem Kanal mit der neuesten eingehenden Nachricht.
    expect(targets.first.room, signal);
    expect(targets.first.route, '/rooms/!signal:x?client=share_target_test');
    expect(targets[1].chat.isRoomOnly, isTrue);
    expect(targets[1].room, group);
    // Suche auch über die Mail-Adresse aus dem Adressbuch.
    expect(shareTargetMatches(targets.first.chat, 'example.org'), isTrue);
    expect(shareTargetMatches(targets.first.chat, 'wander'), isFalse);
  });

  Future<void> pumpSheet(
    WidgetTester tester,
    List<ShareItem> items,
    List<Object?> routed,
  ) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notifier = ValueNotifier(index);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    showShareTargetSheet(context, items, index: notifier),
                child: const Text('teilen'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/rooms/:roomid',
          builder: (context, state) {
            routed
              ..add(state.uri.toString())
              ..add(state.extra);
            return const Scaffold(body: Text('Chat'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('teilen'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Teilen: Zeilen, Suche, Tipp öffnet den Chat mit dem Geteilten', (
    tester,
  ) async {
    final items = <ShareItem>[
      FileShareItem(XFile('/gibt/es/nicht/foto.jpg', mimeType: 'image/jpeg')),
      TextShareItem('https://example.org'),
    ];
    final routed = <Object?>[];
    await pumpSheet(tester, items, routed);

    expect(find.text('Teilen mit …'), findsOneWidget);
    expect(find.text('Ein Foto'), findsOneWidget);
    expect(find.text('Anna Adler'), findsOneWidget);
    expect(find.text('über Signal'), findsOneWidget);
    expect(find.text('Wandergruppe'), findsOneWidget);
    expect(find.text('Bernd Berg'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wander');
    await tester.pump();
    expect(find.text('Anna Adler'), findsNothing);
    expect(find.text('Wandergruppe'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'anna@');
    await tester.pump();
    expect(find.text('Anna Adler'), findsOneWidget);
    expect(find.text('Wandergruppe'), findsNothing);

    await tester.tap(find.text('Anna Adler'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(routed, ['/rooms/!signal:x?client=share_target_test', items]);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Teilen mit …'), findsNothing);
  });

  testWidgets('Weiterleiten: ein Tipp öffnet den Chat, ohne Rückfrage', (
    tester,
  ) async {
    final items = <ShareItem>[
      ContentShareItem({'msgtype': MessageTypes.Text, 'body': 'Hallo'}),
    ];
    final routed = <Object?>[];
    await pumpSheet(tester, items, routed);

    expect(find.text('Weiterleiten an …'), findsOneWidget);
    expect(find.text('Eine Nachricht'), findsOneWidget);

    await tester.tap(find.text('Wandergruppe'));
    // Ein zweiter Tipp während der kurzen Bestätigung zählt nicht.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Bernd Berg'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AlertDialog), findsNothing);
    expect(routed, ['/rooms/!gruppe:x?client=share_target_test', items]);
    expect(find.text('Chat'), findsOneWidget);
  });
}
