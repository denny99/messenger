// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/contacts/birthday.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/birthday_suggestion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ein paar Frames, bis die Leiste auf- oder zugeklappt ist (kein
/// pumpAndSettle: der Sticker könnte animiert sein).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Client client;
  late Room room;
  setUpAll(() async {
    client = Client(
      'birthday_suggestion_test',
      database: await MatrixSdkDatabase.init(
        'birthday_suggestion_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    room = Room(
      id: RoomId('!a:x'),
      client: client,
      membership: Membership.join,
    );
  });

  final now = DateTime(2026, 12, 16, 10);
  final sticker = ImagePackImageContent.fromJson({
    'url': 'mxc://x/geburtstag',
    'body': 'Katze: Alles Gute!',
  });

  ContactPerson person({bool birthday = true}) => ContactPerson.fromEntry(
    ContactBookEntry(
      id: 'anna',
      displayName: 'Anna',
      phones: const [],
      emails: const [],
      birthday: birthday
          ? ContactBirthday(month: now.month, day: now.day)
          : ContactBirthday(month: now.month, day: now.day + 1),
    ),
  );

  Event message(String sender, DateTime at) => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'hallo'},
    eventId: EventId('\$${at.millisecondsSinceEpoch}'),
    senderId: UserId(sender),
    originServerTs: at,
    room: room,
  );

  Widget app(
    SharedPreferences store, {
    required ContactPerson person,
    List<ImagePackImageContent> sent = const [],
  }) => MaterialApp(
    locale: const Locale('de'),
    localizationsDelegates: L10n.localizationsDelegates,
    supportedLocales: L10n.supportedLocales,
    home: Scaffold(
      body: BirthdaySuggestion(
        person: person,
        personKey: 'anna',
        room: room,
        events: const [],
        store: store,
        now: now,
        onSend: (_, s) => sent.add(s),
        stickerOf: (_) => sticker,
        preview: (_) => const SizedBox.square(dimension: 40),
      ),
    ),
  );

  testWidgets('nur am Geburtstag', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await tester.pumpWidget(app(store, person: person(birthday: false)));
    await settle(tester);
    expect(find.text('Alles Gute wünschen'), findsNothing);

    await tester.pumpWidget(app(store, person: person()));
    await settle(tester);
    expect(find.text('Alles Gute wünschen'), findsOneWidget);
  });

  testWidgets('Tipp schickt den Sticker und blendet aus', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final sent = <ImagePackImageContent>[];
    await tester.pumpWidget(app(store, person: person(), sent: sent));
    await settle(tester);
    await tester.tap(find.text('Alles Gute wünschen'));
    await settle(tester);
    expect(sent, [sticker]);
    expect(find.text('Alles Gute wünschen'), findsNothing);
  });

  testWidgets('Ausblenden gilt für heute und bleibt gespeichert', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      // Ein alter Eintrag fällt beim Ausblenden weg.
      'chat.omnigram.birthday_suggestion_dismissed': ['2026-12-15|bob'],
    });
    final store = await SharedPreferences.getInstance();
    await tester.pumpWidget(app(store, person: person()));
    await settle(tester);
    await tester.tap(find.byTooltip('Für heute ausblenden'));
    await settle(tester);
    expect(find.text('Alles Gute wünschen'), findsNothing);
    expect(birthdaySuggestionDismissed(store, 'anna', now), isTrue);
    expect(
      birthdaySuggestionDismissed(
        store,
        'anna',
        now.add(const Duration(days: 1)),
      ),
      isFalse,
    );
    expect(store.getStringList('chat.omnigram.birthday_suggestion_dismissed'), [
      '2026-12-16|anna',
    ]);

    // Neu geöffnet: bleibt weg.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(store, person: person()));
    await settle(tester);
    expect(find.text('Alles Gute wünschen'), findsNothing);
  });

  test('heute schon geschrieben', () {
    const me = '@me:x';
    final yesterday = now.subtract(const Duration(days: 1));
    expect(wroteToday([message('@anna:x', now)], me, now), isFalse);
    expect(wroteToday([message(me, yesterday)], me, now), isFalse);
    expect(
      wroteToday([message('@anna:x', now), message(me, now)], me, now),
      isTrue,
    );
    expect(wroteToday([message(me, now)], null, now), isFalse);
  });
}
