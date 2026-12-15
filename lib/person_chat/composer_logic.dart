import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';

/// Reine Logik des Eingabefelds im Personen-Chat, aus dem früheren
/// Einzelchat (lib/pages/chat/chat.dart) übernommen und ohne Widgets
/// testbar.

/// Listenzeichen, die Enter in der nächsten Zeile fortsetzt; Aufgaben vor
/// einfachen Punkten, weil `- ` auch `- [ ] ` trifft.
const markdownListMarkers = [
  '- [ ] ',
  '- [x] ',
  '* [ ] ',
  '* [x] ',
  '- ',
  '* ',
  '+ ',
];

/// Enter in einer Markdown-Liste: Steht der Cursor in einer Zeile mit
/// Listenzeichen, beginnt die neue Zeile mit demselben Zeichen (eine
/// abgehakte Aufgabe wird zu einer offenen). Ist der Punkt leer, endet die
/// Liste: das Zeichen fällt weg. `null`, wenn die Zeile keine Liste ist; dann
/// macht das Feld einen normalen Zeilenumbruch.
///
/// Anders als der alte Einzelchat fügt das am Cursor ein statt ans Textende
/// und ersetzt eine Auswahl.
TextEditingValue? continueMarkdownList(TextEditingValue value) {
  final text = value.text;
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: text.length);
  final lineStart = text.lastIndexOf('\n', selection.start - 1) + 1;
  final line = text.substring(lineStart, selection.start);
  final marker = markdownListMarkers.firstWhereOrNull(line.startsWith);
  if (marker == null) return null;
  if (line == marker && _restOfLine(text, selection.end).isEmpty) {
    // Leerer Punkt: Liste beenden.
    final newText = text.replaceRange(lineStart, selection.end, '');
    return TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: lineStart),
    );
  }
  final next = '\n${marker.replaceFirst('[x]', '[ ]')}';
  return TextEditingValue(
    text: text.replaceRange(selection.start, selection.end, next),
    selection: TextSelection.collapsed(offset: selection.start + next.length),
  );
}

String _restOfLine(String text, int from) {
  final end = text.indexOf('\n', from);
  return text.substring(from, end == -1 ? text.length : end);
}

/// Der `/befehl` am Anfang von [text], wenn der Client ihn nicht kennt
/// (wie im alten Einzelchat: dann fragt die App, ob der Text als Text raus
/// soll); sonst `null`.
String? unknownCommand(String text, Iterable<String> commands) {
  final match = RegExp(r'^\/(\w+)').firstMatch(text);
  if (match == null) return null;
  final known = commands.map((c) => c.toLowerCase()).toSet();
  return known.contains(match[1]!.toLowerCase()) ? null : match[0];
}

/// Dateiname einer Sprachnachricht: mit erkanntem Typ einheitlich
/// `voice_message_<ms>.<endung>`, sonst der Name der Aufnahme.
String voiceMessageFileName(
  String recorded,
  String? extension, {
  DateTime? now,
}) => extension == null
    ? recorded
    : 'voice_message_${(now ?? DateTime.now()).millisecondsSinceEpoch}'
          '.$extension';

/// Zusatzinhalt eines `m.audio`-Ereignisses, damit andere Clients es als
/// Sprachnachricht mit Wellenform zeigen (MSC3245/MSC1767).
Map<String, Object?> voiceMessageExtraContent({
  required Map<String, Object?> fileInfo,
  required int duration,
  required List<int> waveform,
}) => {
  'info': {...fileInfo, 'duration': duration},
  'org.matrix.msc3245.voice': <String, Object?>{},
  'org.matrix.msc1767.audio': {'duration': duration, 'waveform': waveform},
};

/// Setzt [insert] (etwa ein Emoji aus der Auswahl) an den Cursor oder an
/// die Stelle der Auswahl; ohne Cursor ans Ende.
TextEditingValue insertAtCursor(TextEditingValue value, String insert) {
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  return TextEditingValue(
    text: value.text.replaceRange(selection.start, selection.end, insert),
    // Zusammengesetzte Emojis sind mehrere UTF-16-Zeichen lang.
    selection: TextSelection.collapsed(offset: selection.start + insert.length),
  );
}

/// Rücktaste der Emoji-Auswahl: löscht die Auswahl oder das ganze Zeichen
/// (auch ein zusammengesetztes Emoji) vor dem Cursor.
TextEditingValue deleteBeforeCursor(TextEditingValue value) {
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  if (!selection.isCollapsed) return insertAtCursor(value, '');
  final before = value.text.substring(0, selection.start);
  if (before.isEmpty) return value;
  final kept = before.characters.skipLast(1).toString();
  return TextEditingValue(
    text: kept + value.text.substring(selection.start),
    selection: TextSelection.collapsed(offset: kept.length),
  );
}

/// Markdown-Kürzel (Strg/⌘+B, Strg/⌘+I, nach krille-chan/fluffychat#2843):
/// umschließt die Auswahl mit [marker]. Ohne Auswahl steht der Cursor danach
/// zwischen den Zeichen, mit Auswahl bleibt der Text markiert. Ist die
/// Auswahl schon so umschlossen, fallen die Zeichen wieder weg.
TextEditingValue wrapSelection(TextEditingValue value, String marker) {
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  final text = value.text;
  final inner = selection.textInside(text);
  final start = selection.start;
  final end = selection.end;
  final m = marker.length;
  if (inner.isNotEmpty &&
      start >= m &&
      end + m <= text.length &&
      text.substring(start - m, start) == marker &&
      text.substring(end, end + m) == marker &&
      // `**fett**` nicht als `*` + `*fett*` + `*` lesen.
      !(start - m - 1 >= 0 && text[start - m - 1] == marker[0] && m == 1)) {
    return TextEditingValue(
      text: text.replaceRange(start - m, end + m, inner),
      selection: TextSelection(baseOffset: start - m, extentOffset: end - m),
    );
  }
  return TextEditingValue(
    text: text.replaceRange(start, end, '$marker$inner$marker'),
    selection: inner.isEmpty
        ? TextSelection.collapsed(offset: start + m)
        : TextSelection(baseOffset: start + m, extentOffset: end + m),
  );
}
