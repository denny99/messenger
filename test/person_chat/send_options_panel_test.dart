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
        home: Scaffold(
          body: SendOptionsPanel(
            deleteOnRead: true,
            onDeleteOnReadChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Später senden …'), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });
}
