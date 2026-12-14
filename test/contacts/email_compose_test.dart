import 'package:fluffychat/contacts/email_compose.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Konten aus list-logins', () {
    const reply =
        '* `email:denny.preis@family-price.de` (denny.preis@family-price.de) - `CONNECTED`\n'
        '* `email:elena.preis@family-price.de` (elena.preis@family-price.de) - `CONNECTED`\n'
        '<ul><li><code>email:denny.preis@family-price.de</code></li></ul>';
    expect(emailLoginIds(reply), [
      'email:denny.preis@family-price.de',
      'email:elena.preis@family-price.de',
    ]);
  });

  test('Raum aus der Antwort auf start-chat', () {
    expect(
      roomIdFromReply(
        'Created chat with marvin@example.de: '
        '[marvin@example.de](https://matrix.to/#/!AbC123:family-price.de)',
      ),
      '!AbC123:family-price.de',
    );
    expect(
      roomIdFromReply('<a href="https://matrix.to/#/%21x_Y:family-price.de">'),
      '!x_Y:family-price.de',
    );
    expect(roomIdFromReply('Failed to resolve identifier: kaputt'), isNull);
  });

  test('Absender passend zum eigenen Matrix-Konto', () {
    const logins = [
      'email:elena.preis@family-price.de',
      'email:denny.preis@family-price.de',
    ];
    expect(
      preferredEmailLogin(logins, '@denny:family-price.de'),
      'email:denny.preis@family-price.de',
    );
    expect(preferredEmailLogin(logins, '@laura:family-price.de'), isNull);
    expect(
      preferredEmailLogin(['email:a@b.de'], '@x:family-price.de'),
      'email:a@b.de',
    );
  });
}
