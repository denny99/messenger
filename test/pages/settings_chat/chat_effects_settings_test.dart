import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/settings_chat/chat_effects_settings.dart';
import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    // init behält den ersten Speicher, daher die Werte selbst zurücksetzen.
    await AppSettings.chatEffects.setItem(true);
    await AppSettings.chatEffectsOff.setItem([]);
  });

  Future<SendEffectController> pump(WidgetTester tester) async {
    final effects = SendEffectController();
    addTearDown(effects.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: ChatEffectsSettings(
                effects: effects,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return effects;
  }

  test('sendEffectOn folgt Hauptschalter und einzelnen Schaltern', () async {
    expect(sendEffectOn(SendEffect.love), isTrue);
    await AppSettings.chatEffectsOff.setItem([SendEffect.love.name]);
    expect(sendEffectOn(SendEffect.love), isFalse);
    expect(sendEffectOn(SendEffect.birthday), isTrue);
    await AppSettings.chatEffects.setItem(false);
    expect(sendEffectOn(SendEffect.birthday), isFalse);
  });

  testWidgets('zeigt alle Effekte mit Auslösern', (tester) async {
    await pump(tester);
    expect(find.text('Effekte'), findsOneWidget);
    expect(find.text('Geburtstag'), findsOneWidget);
    expect(find.text('Laser'), findsOneWidget);
    expect(find.textContaining('Ausgelöst von: pew pew'), findsOneWidget);
    // Hauptschalter und je Effekt einer.
    expect(find.byType(Switch), findsNWidgets(1 + SendEffect.values.length));
  });

  testWidgets('einzelner Schalter schaltet nur diesen Effekt aus', (
    tester,
  ) async {
    await pump(tester);
    final row = find.ancestor(
      of: find.text('Liebe'),
      matching: find.byType(ListTile),
    );
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(AppSettings.chatEffectsOff.value, [SendEffect.love.name]);
    expect(sendEffectOn(SendEffect.love), isFalse);
  });

  testWidgets('Vorschau spielt den Effekt', (tester) async {
    final effects = await pump(tester);
    await tester.ensureVisible(find.text('Prost'));
    await tester.tap(find.text('Prost'));
    expect(effects.current?.effect, SendEffect.cheers);
  });

  testWidgets('Hauptschalter aus klappt die Liste zu', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(AppSettings.chatEffects.value, isFalse);
    expect(find.text('Geburtstag'), findsNothing);
  });
}
