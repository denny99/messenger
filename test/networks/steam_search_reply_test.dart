import 'package:fluffychat/contacts/steam_friends.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('liest Freunde aus der Antwort auf search', () {
    const reply =
        'Search results:\n\n'
        '* `76561197992632748` / [Gabe N](https://matrix.to/#/@steam_76561197992632748:family-price.de)\n'
        '* `76561198008696907` / Ohne Link\n'
        '* `76561198028254392` / [Mit Chat](https://matrix.to/#/@steam_76561198028254392:family-price.de) - DM portal: [Mit Chat](https://matrix.to/#/!abc:family-price.de)\n'
        '* `76561198034650129`';
    final friends = parseSteamSearchReply(reply);
    expect(friends.map((f) => f.steamId), [
      '76561197992632748',
      '76561198008696907',
      '76561198028254392',
      '76561198034650129',
    ]);
    expect(friends.map((f) => f.name), [
      'Gabe N',
      'Ohne Link',
      'Mit Chat',
      '76561198034650129',
    ]);
  });
}
