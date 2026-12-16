import 'package:fluffychat/contacts/contact_book.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unter Android liegt das private Adressbuch meist bei Google: Die App darf
/// es nicht wie ein Firmenkonto behandeln.
void main() {
  test('privates Google-Konto unter Android ist keine Firma', () {
    expect(isCompanyContainer('anna@gmail.com', 'google'), isFalse);
    expect(isCompanyContainer('Anna@googlemail.com', 'google'), isFalse);
    expect(isCompanyContainer('anna@firma.example', 'google'), isTrue);
  });

  test('Konten von iPhone und Mac wie bisher', () {
    expect(isCompanyContainer('iCloud', 'cardDAV'), isFalse);
    expect(isCompanyContainer('anna@gmail.com', 'cardDAV'), isTrue);
    expect(isCompanyContainer('', 'local'), isFalse);
    expect(isCompanyContainer('', 'exchange'), isTrue);
  });
}
