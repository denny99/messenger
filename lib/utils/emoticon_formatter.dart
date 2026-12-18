import 'package:flutter/services.dart';

/// Klassische Text-Smileys und das Emoji, durch das sie ersetzt werden.
const emoticonToEmoji = <String, String>{
  ':)': '🙂',
  ':-)': '🙂',
  '(:': '🙂',
  ':D': '😃',
  ':-D': '😃',
  'XD': '😆',
  'xD': '😆',
  'XDD': '😆',
  ':(': '🙁',
  ':-(': '🙁',
  ':\'(': '😢',
  ';)': '😉',
  ';-)': '😉',
  ':P': '😛',
  ':-P': '😛',
  ':p': '😛',
  ':-p': '😛',
  ';P': '😜',
  ':O': '😮',
  ':-O': '😮',
  ':o': '😮',
  ':-o': '😮',
  ':|': '😐',
  ':-|': '😐',
  ':*': '😘',
  ':-*': '😘',
  ':3': '😺',
  '<3': '❤️',
  '</3': '💔',
  'B)': '😎',
  'B-)': '😎',
  '8)': '😎',
  '>:(': '😠',
  ':@': '😠',
  'O:)': '😇',
  ':\$': '😳',
  '^^': '😊',
  '^_^': '😊',
  '-_-': '😑',
  'o.O': '😲',
  'O.o': '😲',
};

/// Ersetzt beim Tippen ein Text-Smiley durch das echte Emoji, sobald danach
/// ein Leerzeichen getippt wird. Das Smiley muss ein eigenes Wort sein
/// (Textanfang oder Leerraum davor), damit z. B. `http://` oder `(8)` in
/// Fließtext unangetastet bleiben.
class EmoticonFormatter extends TextInputFormatter {
  const EmoticonFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final sel = newValue.selection;
    if (!sel.isValid || !sel.isCollapsed) return newValue;
    // Nur genau ein neu getipptes Leerzeichen auslöst die Ersetzung.
    if (newValue.text.length != oldValue.text.length + 1) return newValue;
    final spaceAt = sel.baseOffset - 1;
    if (spaceAt < 0 || newValue.text[spaceAt] != ' ') return newValue;

    final before = newValue.text.substring(0, spaceAt);
    final tokenStart =
        before.lastIndexOf(RegExp(r'\s')) + 1; // 0, wenn kein Leerraum
    final emoji = emoticonToEmoji[before.substring(tokenStart)];
    if (emoji == null) return newValue;

    final text =
        '${before.substring(0, tokenStart)}$emoji ${newValue.text.substring(spaceAt + 1)}';
    final cursor = tokenStart + emoji.length + 1;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
