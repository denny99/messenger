import 'package:fluffychat/utils/emoticon_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _v(String t) => TextEditingValue(
  text: t,
  selection: TextSelection.collapsed(offset: t.length),
);

String _type(String before, String after) =>
    const EmoticonFormatter().formatEditUpdate(_v(before), _v(after)).text;

void main() {
  test('ersetzt Smiley am Textanfang und nach Leerraum', () {
    expect(_type(':)', ':) '), '🙂 ');
    expect(_type('hi XD', 'hi XD '), 'hi 😆 ');
    expect(_type('a\n<3', 'a\n<3 '), 'a\n❤️ ');
  });

  test('lässt Smileys mitten im Wort in Ruhe', () {
    expect(_type('http://', 'http:// '), 'http:// ');
    expect(_type('(8)', '(8) '), '(8) ');
  });

  test('ersetzt nicht ohne Leerzeichen und nicht beim Einfügen', () {
    expect(_type(':', ':)'), ':)');
    expect(_type('', ':) '), ':) ');
  });
}
