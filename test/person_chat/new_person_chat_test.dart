// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/person_chat_page.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/person_chat/start_choices.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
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

ContactPerson _anna() => ContactPerson.fromEntry(
  const ContactBookEntry(
    id: 'book-1',
    displayName: 'Anna Adler',
    phones: [],
    emails: ['anna@example.org'],
  ),
);

void main() {
  test('Person ohne Chat: eigener Schlüssel, im Index unter withoutChat', () {
    final anna = _anna();
    final key = newChatKey(anna);
    expect(userIdOfPersonChatKey(key), isNull);
    expect(roomIdOfPersonChatKey(key), isNull);
    final index = PersonChatIndex.of(ContactIndex([anna], const []));
    expect(index.byKey, isEmpty);
    expect(index.withoutChat[key], same(anna));
    // Ohne Chat steht sie in keiner Chatliste.
    expect(index.find(key), isNull);
  });

  test('Kanäle für einen neuen Chat: die Mail-Adresse', () {
    final choices = personStartChoices(_anna());
    expect(choices, hasLength(1));
    expect(choices.single.email, isTrue);
    expect(choices.single.identifier, 'anna@example.org');
  });

  testWidgets('Chatfenster öffnet ohne Chat: Person, Kanal, Eingabe', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await AppSettings.init(loadWebConfigFile: false);
    final client = await tester.runAsync(
      () async => Client(
        'new_person_chat_test',
        database: await MatrixSdkDatabase.init(
          'new_person_chat_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final anna = _anna();
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client!, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: PersonChatPage(personKey: newChatKey(anna), newPerson: anna),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Anna Adler'), findsOneWidget);
    expect(find.text('Noch keine Nachrichten mit Anna Adler.'), findsOneWidget);
    expect(find.text('Diesen Chat gibt es nicht mehr.'), findsNothing);
    // Der einzige Kanal ist die Mail-Adresse, vorgewählt.
    expect(find.text('Neue Mail: erste Zeile ist der Betreff'), findsOneWidget);

    final send = find.byKey(const Key('person_chat_send_button'));
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Hallo Anna');
    await tester.pump();
    expect(tester.widget<IconButton>(send).onPressed, isNotNull);

    // Die Kanalwahl zeigt die Mail-Adresse.
    await tester.tap(find.byTooltip('Kanal wählen'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('anna@example.org'), findsOneWidget);
    await tester.tap(find.text('anna@example.org'));
    // Kein pumpAndSettle: das Logo der leeren Seite bewegt sich dauernd.
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('Geteilter Text landet in der Eingabe, auch ein zweites Mal', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await AppSettings.init(loadWebConfigFile: false);
    final client = await tester.runAsync(
      () async => Client(
        'share_into_chat_test',
        database: await MatrixSdkDatabase.init(
          'share_into_chat_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final anna = _anna();
    const roomId = '!geteilt:x';
    PendingShare.put(roomId, [TextShareItem('https://example.org')]);
    // Neu gebaut mit demselben Schlüssel, wie go_router dieselbe Route.
    final rebuild = ValueNotifier(0);
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client!, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: ValueListenableBuilder(
            valueListenable: rebuild,
            builder: (_, _, _) => PersonChatPage(
              key: const ValueKey('anna'),
              personKey: newChatKey(anna),
              newPerson: anna,
              roomId: roomId,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    String input() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(input(), 'https://example.org');
    expect(PendingShare.has(roomId), isFalse);

    PendingShare.put(roomId, [TextShareItem('Noch was')]);
    rebuild.value++;
    await tester.pump(const Duration(milliseconds: 100));
    expect(input(), 'https://example.org\nNoch was');
    expect(PendingShare.has(roomId), isFalse);
    await tester.pump(const Duration(milliseconds: 500));
  });
}
