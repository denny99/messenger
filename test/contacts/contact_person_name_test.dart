import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const empty = ContactBookEntry(
    id: '9',
    displayName: ' ',
    phones: [],
    emails: [],
  );

  test('Name aus Adressbuch, sonst Nummer, sonst Adresse', () {
    expect(
      ContactPerson.fromEntry(
        const ContactBookEntry(
          id: '1',
          displayName: '',
          phones: [ContactPhone(label: 'mobil', value: '0151 1')],
          emails: ['a@b.de'],
        ),
      ).name,
      '0151 1',
    );
    expect(
      ContactPerson.fromEntry(
        const ContactBookEntry(
          id: '2',
          displayName: '',
          phones: [],
          emails: ['a@b.de'],
        ),
      ).name,
      'a@b.de',
    );
  });

  test('ganz ohne Angaben: Name in der Sprache der App vom Aufrufer', () {
    expect(
      ContactPerson.fromEntry(empty, L10nDe().contactsUnnamed).name,
      'Ohne Namen',
    );
    expect(
      ContactPerson.fromEntry(empty, L10nEn().contactsUnnamed).name,
      'No name',
    );
    // Ohne Context (Index der Chats, Siri, MCP) bleibt er leer.
    expect(ContactPerson.fromEntry(empty).name, '');
  });
}
