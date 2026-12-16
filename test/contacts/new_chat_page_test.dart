// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contacts_page.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  testWidgets('Neuer Chat: Kontakte mit Suche und „Neue Gruppe“, ohne Link '
      'und QR; Tipp öffnet den Chat', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await AppSettings.init(loadWebConfigFile: false);
    final client = await tester.runAsync(
      () async => Client(
        'new_chat_page_test',
        database: await MatrixSdkDatabase.init(
          'new_chat_page_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    client!.rooms.add(
      Room(
        id: RoomId('!anna:x'),
        client: client,
        membership: Membership.join,
        summary: RoomSummary.fromJson({
          'm.heroes': ['@anna:x'],
          'm.joined_member_count': 2,
        }),
      ),
    );
    final router = GoRouter(
      initialLocation: '/rooms/newprivatechat',
      routes: [
        GoRoute(
          path: '/rooms/newprivatechat',
          builder: (_, _) => const ContactsPage(newChat: true),
        ),
        GoRoute(
          path: '/rooms/newgroup',
          builder: (_, _) => const Text('Gruppe anlegen'),
        ),
        GoRoute(
          path: '/rooms/:id',
          builder: (_, state) => Text('Raum ${state.pathParameters['id']}'),
        ),
      ],
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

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
    await settle();

    expect(find.text('Neuer Chat'), findsOneWidget);
    expect(find.text('Neue Gruppe'), findsOneWidget);
    expect(find.textContaining('Einladungslink'), findsNothing);
    expect(find.textContaining('QR'), findsNothing);
    expect(find.text('Kontakte'), findsNothing);

    // Matrix-ID, die kein Kontakt ist: eigener Eintrag.
    await tester.enterText(find.byType(TextField), '@bob:y.de');
    await settle();
    expect(find.text('Chat mit @bob:y.de'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'anna');
    await settle();
    // Ohne Mitglieder-Status nennt das SDK den Raum „Group with Anna“.
    await tester.tap(find.text('Group with Anna'));
    await settle();
    expect(find.text('Raum !anna:x'), findsOneWidget);

    router.go('/rooms/newprivatechat');
    await settle();
    await tester.tap(find.text('Neue Gruppe'));
    await settle();
    expect(find.text('Gruppe anlegen'), findsOneWidget);
  });
}
