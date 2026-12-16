import 'dart:convert';

import 'package:fluffychat/contacts/birthday.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {bool disableAnimations = false}) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: L10n.localizationsDelegates,
  supportedLocales: L10n.supportedLocales,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 1×1-PNG als Bild aus dem Adressbuch.
const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

void main() {
  testWidgets('Geburtstag: Partyhut am Bild und Hinweis', (tester) async {
    final today = DateTime.now();
    ContactPerson person(ContactBirthday? birthday) => ContactPerson.fromEntry(
      ContactBookEntry(
        id: '1',
        displayName: 'Anna',
        phones: const [],
        emails: const [],
        birthday: birthday,
        // Mit Bild aus dem Adressbuch, sonst braucht Avatar einen Client.
        thumbnail: base64Decode(_pixel),
      ),
    );
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            PersonAvatar(
              person(ContactBirthday(month: today.month, day: today.day)),
            ),
            const BirthdayHint(),
          ],
        ),
      ),
    );
    await _settle(tester);
    expect(find.image(const AssetImage(PartyHat.asset)), findsOneWidget);
    expect(find.text('Hat heute Geburtstag'), findsOneWidget);

    final other = today.add(const Duration(days: 40));
    await tester.pumpWidget(
      _app(
        PersonAvatar(
          person(ContactBirthday(month: other.month, day: other.day)),
        ),
      ),
    );
    await _settle(tester);
    expect(find.image(const AssetImage(PartyHat.asset)), findsNothing);
  });
}
