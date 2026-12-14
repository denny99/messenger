import 'package:flutter_test/flutter_test.dart';

import 'package:fluffychat/contacts/network_reach.dart';

void main() {
  test('Raum-ID aus der Antwort auf start-chat', () {
    expect(
      roomIdFromStartChatReply(
        'Created chat with Günther: [Günther](https://matrix.to/#/!AbC123:family-price.de)',
      ),
      '!AbC123:family-price.de',
    );
    expect(
      roomIdFromStartChatReply(
        'You already have a direct chat with X at <a href="https://matrix.to/#/%21xyz%3Afamily-price.de?via=family-price.de">X</a>',
      ),
      '!xyz:family-price.de',
    );
    expect(
      roomIdFromStartChatReply('Identifier <code>+49171</code> not found'),
      isNull,
    );
  });
}
