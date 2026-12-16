import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/attachments/attachment_tray.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

XFile _file(String name) =>
    XFile.fromData(Uint8List.fromList([1, 2, 3]), name: name, path: name);

Widget _host(ValueListenable<List<XFile>> files, {bool reduced = false}) =>
    MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: L10n.localizationsDelegates,
      supportedLocales: L10n.supportedLocales,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(
          body: ValueListenableBuilder<List<XFile>>(
            valueListenable: files,
            builder: (_, files, _) =>
                AttachmentTray(files: files, onRemove: (_) {}),
          ),
        ),
      ),
    );

/// Wie weit die Kachel mit [name] aufgeklappt ist (0 = weg, 1 = ganz da).
double _size(WidgetTester tester, String name) => tester
    .widget<SizeTransition>(
      find
          .ancestor(of: find.text(name), matching: find.byType(SizeTransition))
          .first,
    )
    .sizeFactor
    .value;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('Anhänge: neue wachsen herein, entfernte schrumpfen weg', (
    tester,
  ) async {
    final a = _file('a.txt');
    final b = _file('b.txt');
    final files = ValueNotifier([a]);
    await tester.pumpWidget(_host(files));
    await _settle(tester);
    // Was beim ersten Bauen da ist, steht sofort.
    expect(_size(tester, 'a.txt'), 1.0);

    files.value = [a, b];
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    expect(_size(tester, 'b.txt'), inExclusiveRange(0.0, 1.0));
    await _settle(tester);
    expect(_size(tester, 'b.txt'), 1.0);

    files.value = [b];
    await tester.pump();
    await tester.pump(Motion.exit ~/ 2);
    expect(find.text('a.txt'), findsOneWidget);
    expect(_size(tester, 'a.txt'), inExclusiveRange(0.0, 1.0));
    await _settle(tester);
    expect(find.text('a.txt'), findsNothing);
    expect(_size(tester, 'b.txt'), 1.0);
  });

  testWidgets('Anhänge: mit „Bewegung reduzieren“ sofort da und weg', (
    tester,
  ) async {
    final a = _file('a.txt');
    final b = _file('b.txt');
    final files = ValueNotifier([a]);
    await tester.pumpWidget(_host(files, reduced: true));
    await _settle(tester);

    files.value = [a, b];
    await tester.pump();
    await tester.pump();
    expect(_size(tester, 'b.txt'), 1.0);

    files.value = [b];
    await tester.pump();
    await tester.pump();
    expect(find.text('a.txt'), findsNothing);
  });
}
