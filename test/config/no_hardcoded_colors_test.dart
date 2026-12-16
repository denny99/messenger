import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Wächter: Widgets nehmen Farben aus dem Theme (`colorScheme`,
/// `AppColors` in `lib/config/app_colors.dart`), nicht fest im Code.
///
/// Erlaubt sind `Colors.transparent`, Schwarz mit Transparenz für Schatten
/// und Abdunklungen (`Colors.black.withAlpha(…)`, `Colors.black54`) und
/// Zeilen mit einem Kommentar `// theme-ok: <Grund>` am Ende, etwa für
/// QR-Codes.
void main() {
  /// Dateien, die selbst Farben festlegen.
  const allowedFiles = {
    'lib/config/app_colors.dart',
    'lib/config/app_config.dart',
    'lib/utils/code_highlight_theme.dart',
  };

  /// Vorläufig: höchstens so viele Fundstellen je Datei. Räumt der
  /// Dialog-Umbau auf; danach die Einträge entfernen.
  const pendingFindings = {
    'lib/pages/key_verification/key_verification_dialog.dart': 1,
    'lib/widgets/adaptive_dialogs/public_room_dialog.dart': 1,
    'lib/widgets/adaptive_dialogs/user_dialog.dart': 1,
  };

  test('keine festen Farben in lib/', () {
    final problems = <String>[];
    final files =
        Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final path = file.path.replaceAll(r'\', '/');
      if (allowedFiles.contains(path)) continue;
      final findings = hardcodedColors(file.readAsStringSync());
      final pending = pendingFindings[path] ?? 0;
      if (findings.length <= pending) continue;
      for (final finding in findings) {
        problems.add('$path:${finding.line}: ${finding.text}');
      }
    }
    expect(
      problems,
      isEmpty,
      reason:
          'Farben aus Theme.of(context).colorScheme oder AppColors nehmen '
          '(lib/config/app_colors.dart). Echte Ausnahmen (QR-Code, Grafik) '
          'mit „// theme-ok: <Grund>“ am Zeilenende markieren.',
    );
  });

  group('hardcodedColors', () {
    test('findet benannte Farben, Hex-Werte und Color.from…', () {
      final found = hardcodedColors('''
final a = Colors.red;
final b = Colors.green.shade700;
final c = Color(0xFF123456);
final d = Color.fromARGB(255, 1, 2, 3);
final e = Color.fromRGBO(1, 2, 3, 1);
final f = Colors
    .white;
''');
      expect(found.map((f) => f.line), [1, 2, 3, 4, 5, 6]);
    });

    test('lässt Erlaubtes durch', () {
      final found = hardcodedColors('''
final a = Colors.transparent;
final b = Colors.black.withAlpha(60);
final c = Colors.black.withValues(alpha: 0.5);
final d = Colors.black54;
final e = Colors.white; // theme-ok: QR
final f = AppColors.of(context).success;
final g = CupertinoColors.label;
final h = HSLColor.fromAHSL(1, 2, 3, 4);
// Kommentar über Colors.red
/// Doku mit [Colors.red]
''');
      expect(found, isEmpty);
    });

    test('theme-ok braucht einen Grund', () {
      expect(
        hardcodedColors('final a = Colors.white; // theme-ok:'),
        hasLength(1),
      );
    });
  });
}

typedef ColorFinding = ({int line, String text});

final _colorPattern = RegExp(
  r'(?<![\w.])(?:Colors\s*\.\s*(\w+)(\s*\.\s*with(?:Alpha|Opacity|Values)\b)?'
  r'|Color\(\s*0x|Color\.from(?:ARGB|RGBO)\b)',
);
final _themeOk = RegExp(r'//\s*theme-ok:\s*\S');
final _blackWithAlpha = RegExp(r'^black\d\d$');

/// Feste Farben in [source] mit Zeilennummer (ab 1).
List<ColorFinding> hardcodedColors(String source) {
  final lines = source.split('\n');
  final lineStarts = <int>[0];
  for (var i = 0; i < source.length; i++) {
    if (source.codeUnitAt(i) == 10) lineStarts.add(i + 1);
  }
  int lineOf(int offset) {
    var line = 0;
    while (line + 1 < lineStarts.length && lineStarts[line + 1] <= offset) {
      line++;
    }
    return line;
  }

  final findings = <ColorFinding>[];
  for (final match in _colorPattern.allMatches(source)) {
    final name = match.group(1);
    if (name == 'transparent') continue;
    if (name == 'black' && match.group(2) != null) continue;
    if (name != null && _blackWithAlpha.hasMatch(name)) continue;
    final startLine = lineOf(match.start);
    final endLine = lineOf(match.end);
    final startText = lines[startLine];
    final commentAt = startText.indexOf('//');
    final column = match.start - lineStarts[startLine];
    if (commentAt != -1 && commentAt < column) continue;
    if (_themeOk.hasMatch(lines[endLine])) continue;
    findings.add((line: startLine + 1, text: startText.trim()));
  }
  return findings;
}
