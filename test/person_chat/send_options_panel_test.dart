import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/composer_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Sendeoptionen: Schalter bleibt im Fenster, Zeiten melden '
      'den Zeitpunkt', (tester) async {
    bool? deleteOnRead;
    DateTime? scheduled;
    var picked = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: SendOptionsPanel(
            deleteOnRead: false,
            onDeleteOnReadChanged: (v) => deleteOnRead = v,
            onSchedule: (t) => scheduled = t,
            onPickTime: () => picked = true,
            now: DateTime(2026, 12, 16, 11, 25),
          ),
        ),
      ),
    );
    await _loadL10n(tester);

    expect(find.text('Sendeoptionen'), findsOneWidget);
    await tester.tap(find.text('Nach dem Lesen löschen'));
    expect(deleteOnRead, isTrue);

    await tester.tap(find.text('In einer Stunde'));
    expect(scheduled, DateTime(2026, 12, 16, 12, 25));

    await tester.tap(find.text('Später senden …'));
    expect(picked, isTrue);
  });

  testWidgets('ohne Planen nur der Schalter', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: SendOptionsPanel(
            deleteOnRead: true,
            onDeleteOnReadChanged: (_) {},
          ),
        ),
      ),
    );
    await _loadL10n(tester);
    expect(find.text('Später senden …'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });
}

/// Die Übersetzungen laden asynchron.
Future<void> _loadL10n(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
