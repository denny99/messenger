import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/emoji_picker_dialog.dart';
import 'package:fluffychat/widgets/panel_chrome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('Emoji-Auswahl wie das Sticker-Fenster: Suche oben, '
      'Kategorien unten', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: EmojiPickerDialog(
            onEmojiSelected: (_, emoji) => picked = emoji.emoji,
            onBackspacePressed: () {},
          ),
        ),
      ),
    );
    await settle(tester);

    final search = tester.getRect(find.byType(PanelSearchField));
    final bar = tester.getRect(find.byType(PanelBar));
    expect(search.top, lessThan(bar.top));
    expect(bar.bottom, 500);
    expect(find.byTooltip('Löschen'), findsOneWidget);

    await tester.tap(find.byTooltip('Tiere & Natur'));
    await settle(tester);
    expect(find.byKey(const Key('emojiScrollView')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'pizza');
    await settle(tester);
    expect(find.byType(PanelBar), findsNothing);
    await tester.tap(find.text('🍕', findRichText: true).first);
    expect(picked, '🍕');

    await tester.tap(find.byTooltip('Suche leeren'));
    await settle(tester);
    expect(find.byType(PanelBar), findsOneWidget);
  });
}
