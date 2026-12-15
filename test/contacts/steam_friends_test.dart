import 'package:fluffychat/contacts/steam_friends.dart';
import 'package:flutter_test/flutter_test.dart';

List<SteamFriend> friends(List<String> ids) => [
  for (final id in ids) SteamFriend(id, id),
];

void main() {
  test('feiner suchen nur bei zehn echten Präfix-Treffern', () {
    final ten = friends([for (var i = 0; i < 10; i++) '765611979${i}0000000']);
    expect(shouldRefineSteamSearch('7656119', ten), isTrue);
    expect(shouldRefineSteamSearch('76561197', ten), isTrue);
    // Die Bridge liefert für "765611971" wieder dieselben zehn, die aber
    // nicht mit dem Anfang beginnen: nicht weiter verzweigen.
    expect(shouldRefineSteamSearch('765611971', ten), isFalse);
  });

  test('weniger als zehn Treffer: nicht feiner suchen', () {
    expect(
      shouldRefineSteamSearch('7656119', friends(['76561197960000000'])),
      isFalse,
    );
  });

  test('Suchgrenze ist klein', () {
    expect(SteamFriends.maxSearches, lessThanOrEqualTo(20));
  });

  test('Antwort auf friends wird erkannt und gelesen', () {
    const reply =
        'Steam friends (2):\n'
        '* `76561198000000001` / Anna\n'
        '* `76561198000000002` / zora\n'
        '<p>Steam friends (2):</p>';
    expect(isSteamFriendsReply(reply), isTrue);
    final list = parseSteamSearchReply(reply);
    expect(list.map((f) => f.name), ['Anna', 'zora']);
    expect(
      isSteamFriendsReply('Unknown command, use the `help` command for help.'),
      isFalse,
    );
  });
}
