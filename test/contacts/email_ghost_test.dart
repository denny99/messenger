import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Localpart wie mautrix EncodeUserLocalpart zurück', () {
    expect(decodeUserLocalpart('email=3aanna=40x.de'), 'email:anna@x.de');
    // Großbuchstabe als _x, Unterstrich als __.
    expect(
      decodeUserLocalpart('email=3a_marvin._k__x=40_web.de'),
      'email:Marvin.K_x@Web.de',
    );
    // UTF-8 byteweise.
    expect(decodeUserLocalpart('j=c3=bcrgen'), 'jürgen');
    expect(decodeUserLocalpart('a+b-c.d'), 'a+b-c.d');
  });

  test('Kaputte Localparts ergeben null', () {
    expect(decodeUserLocalpart('abc_'), isNull);
    expect(decodeUserLocalpart('a_1'), isNull);
    expect(decodeUserLocalpart('a=4'), isNull);
    expect(decodeUserLocalpart('a=zz'), isNull);
    expect(decodeUserLocalpart('=c3'), isNull); // halbes UTF-8-Zeichen
  });

  test('Adresse hinter dem Ghost der Mail-Bridge', () {
    expect(
      emailOfGhost('@email_email=3a_max._m__x=40_example.org:family-price.de'),
      'max.m_x@example.org',
    );
    expect(emailOfGhost('@email_email=3aanna=40x.de:x.de'), 'anna@x.de');
    // Der Bot, andere Netze und fremde Ghost-IDs sind keine Adresse.
    expect(emailOfGhost('@emailbot:x.de'), isNull);
    expect(emailOfGhost('@whatsapp_49157:x.de'), isNull);
    expect(emailOfGhost('@email_thread=3aabc:x.de'), isNull);
    expect(emailOfGhost('@email_email=3akeine-adresse:x.de'), isNull);
  });

  test('Sammeladressen der Mail-Bridge', () {
    // Ghost aus Adresse und Name (GitHub im Namen von Marvin).
    expect(
      isCollectiveMailGhost(
        '@email_email=3anotifications=40github.com=23marvin-seith:x.de',
      ),
      isTrue,
    );
    expect(
      isCollectiveMailGhost('@email_email=3anoreply=40bank.de:x.de'),
      isTrue,
    );
    expect(
      isCollectiveMailGhost('@email_email=3ano-reply+abc=40shop.de:x.de'),
      isTrue,
    );
    expect(
      isCollectiveMailGhost('@email_email=3arepo=40noreply.github.com:x.de'),
      isTrue,
    );
    // Normale Adressen und andere Netze nicht.
    expect(
      isCollectiveMailGhost('@email_email=3amarvin=40seithfamily.de:x.de'),
      isFalse,
    );
    expect(isCollectiveMailGhost('@email_email=3anora=40x.de:x.de'), isFalse);
    expect(isCollectiveMailGhost('@whatsapp_49157:x.de'), isFalse);
  });

  test('Adressen ohne Mail-Chat fürs Kanal-Menü', () {
    expect(
      addressesWithoutEmailChat(
        [' Anna@X.de ', 'anna@x.de', 'bob@y.de', 'keine'],
        ['@email_email=3a_anna=40_x.de:x.de', '@whatsapp_49157:x.de'],
      ),
      ['bob@y.de'],
    );
    expect(addressesWithoutEmailChat(const [], const []), isEmpty);
  });

  test('Alter Personen-Schlüssel führt zur Matrix-ID zurück', () {
    const id = '@signal_abc:x.de';
    expect(userIdOfPersonChatKey(personChatKey([id])), id);
    expect(userIdOfPersonChatKey('kein*schlüssel'), isNull);
    expect(userIdOfPersonChatKey('YWJj'), isNull); // „abc“, keine Matrix-ID
  });
}
