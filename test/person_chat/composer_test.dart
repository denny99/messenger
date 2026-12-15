import 'package:fluffychat/person_chat/composer_logic.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _at(String text, [int? offset]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: offset ?? text.length),
);

void main() {
  group('continueMarkdownList', () {
    test('setzt einen Punkt in der nächsten Zeile fort', () {
      final v = continueMarkdownList(_at('Einkauf:\n- Milch'))!;
      expect(v.text, 'Einkauf:\n- Milch\n- ');
      expect(v.selection.baseOffset, v.text.length);
    });

    test('abgehakte Aufgabe wird zur offenen', () {
      final v = continueMarkdownList(_at('- [x] erledigt'))!;
      expect(v.text, '- [x] erledigt\n- [ ] ');
    });

    test('fügt am Cursor ein, nicht am Ende', () {
      final v = continueMarkdownList(_at('* eins\n* zwei', 6))!;
      expect(v.text, '* eins\n* \n* zwei');
      expect(v.selection.baseOffset, 9);
    });

    test('leerer Punkt beendet die Liste', () {
      final v = continueMarkdownList(_at('- a\n- '))!;
      expect(v.text, '- a\n');
      expect(v.selection.baseOffset, 4);
    });

    test('ohne Liste nichts', () {
      expect(continueMarkdownList(_at('Hallo')), isNull);
      expect(continueMarkdownList(_at('-kein Punkt')), isNull);
    });
  });

  group('unknownCommand', () {
    const commands = ['me', 'shrug', 'react'];
    test('bekannte Befehle und normaler Text', () {
      expect(unknownCommand('/me winkt', commands), isNull);
      expect(unknownCommand('/ME winkt', commands), isNull);
      expect(unknownCommand('Hallo /foo', commands), isNull);
    });
    test('unbekannter Befehl', () {
      expect(unknownCommand('/foo bar', commands), '/foo');
    });
  });

  group('Sprachnachricht', () {
    test('Dateiname mit erkanntem Typ', () {
      final now = DateTime.fromMillisecondsSinceEpoch(42);
      expect(
        voiceMessageFileName('rec.m4a', 'm4a', now: now),
        'voice_message_42.m4a',
      );
      expect(voiceMessageFileName('rec.bin', null), 'rec.bin');
    });

    test('Inhalt mit Dauer, Wellenform und Voice-Kennung', () {
      final content = voiceMessageExtraContent(
        fileInfo: {'mimetype': 'audio/ogg', 'size': 10},
        duration: 1500,
        waveform: [1, 2, 3],
      );
      expect(content['info'], {
        'mimetype': 'audio/ogg',
        'size': 10,
        'duration': 1500,
      });
      expect(content['org.matrix.msc3245.voice'], isEmpty);
      expect(content['org.matrix.msc1767.audio'], {
        'duration': 1500,
        'waveform': [1, 2, 3],
      });
    });
  });

  group('Emoji-Auswahl', () {
    test('setzt am Cursor ein und ersetzt die Auswahl', () {
      expect(insertAtCursor(_at('ab', 1), '👍').text, 'a👍b');
      final v = insertAtCursor(
        const TextEditingValue(
          text: 'abc',
          selection: TextSelection(baseOffset: 0, extentOffset: 2),
        ),
        '😀',
      );
      expect(v.text, '😀c');
      expect(v.selection.baseOffset, 2);
    });

    test('Rücktaste löscht ein ganzes Emoji vor dem Cursor', () {
      final v = deleteBeforeCursor(_at('a👍🏽b', 5));
      expect(v.text, 'ab');
      expect(v.selection.baseOffset, 1);
    });
  });

  group('wrapSelection (#2843)', () {
    TextEditingValue sel(String text, int start, int end) => TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: start, extentOffset: end),
    );

    test('ohne Auswahl: Cursor zwischen die Zeichen', () {
      final v = wrapSelection(_at('Hallo ', 6), '**');
      expect(v.text, 'Hallo ****');
      expect(v.selection, const TextSelection.collapsed(offset: 8));
    });

    test('Auswahl wird fett und bleibt markiert', () {
      final v = wrapSelection(sel('Hallo Welt', 6, 10), '**');
      expect(v.text, 'Hallo **Welt**');
      expect(v.selection.textInside(v.text), 'Welt');
    });

    test('zweimal drücken nimmt es wieder weg', () {
      final once = wrapSelection(sel('Hallo Welt', 6, 10), '*');
      final twice = wrapSelection(once, '*');
      expect(twice.text, 'Hallo Welt');
      expect(twice.selection.textInside(twice.text), 'Welt');
    });

    test('kursiv in fettem Text wird fett und kursiv', () {
      final v = wrapSelection(sel('**fett**', 2, 6), '*');
      expect(v.text, '***fett***');
    });

    test('ohne gültige Auswahl ans Ende', () {
      final v = wrapSelection(const TextEditingValue(text: 'ab'), '*');
      expect(v.text, 'ab**');
      expect(v.selection.baseOffset, 3);
    });
  });
}
