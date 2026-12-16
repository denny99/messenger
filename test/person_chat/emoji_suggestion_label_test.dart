import 'package:fluffychat/pages/chat/input_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Emoji-Vorschlag: passendes Stichwort, dazu zwei unterscheidende', () {
    final label = emojiSuggestionLabel(
      'Boden | Gesicht | haha | hehe | lachen | lol | lustig | Smiley',
      'lol',
    );
    expect(label.match, 'lol');
    expect(label.hint, 'Boden, haha');
  });

  test('Emoji-Vorschlag: Treffer im Wort, Großschreibung egal', () {
    final label = emojiSuggestionLabel('Lolli | Lutscher | Süßigkeit', 'lol');
    expect(label.match, 'Lolli');
    expect(label.hint, 'Lutscher, Süßigkeit');
  });

  test('Emoji-Vorschlag: ohne Treffer das erste Stichwort', () {
    final label = emojiSuggestionLabel('Herz | Liebe | rot', 'xyz');
    expect(label.match, 'Herz');
    expect(label.hint, 'Liebe, rot');
  });
}
