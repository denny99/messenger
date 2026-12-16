// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/input_bar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FakeMatrix extends MatrixState {
  final Client fake;
  final SharedPreferences fakeStore;
  _FakeMatrix(this.fake, this.fakeStore);
  @override
  Client get client => fake;
  @override
  SharedPreferences get store => fakeStore;
}

/// Ein paar Bilder weiter; `pumpAndSettle` wartet sonst auf den
/// Ladekreis des Sticker-Bilds.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('`:`-Liste: Pfeiltasten markieren, Auswahl nimmt die Zeile, '
      'Sticker gehen raus', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'input_bar_suggestions_test',
        database: await MatrixSdkDatabase.init(
          'input_bar_suggestions_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final room = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    client.rooms.add(room);
    room.setState(
      StrippedStateEvent(
        type: 'im.ponies.room_emotes',
        stateKey: 'hunde',
        senderId: UserId('@a:x'),
        content: {
          'pack': {
            'display_name': 'Hunde',
            'usage': ['sticker'],
          },
          'images': {
            'hund_lacht': {'url': 'mxc://x/lacht', 'body': 'Hund lacht, lol'},
            'hund_schlaeft': {
              'url': 'mxc://x/schlaeft',
              'body': 'Hund schläft',
            },
          },
        },
      ),
    );

    final controller = TextEditingController();
    final suggestions = InputBarSuggestions();
    ImagePackImageContent? sent;
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Column(
              children: [
                const Spacer(),
                InputBar(
                  room: room,
                  controller: controller,
                  focusNode: FocusNode(),
                  autofocus: true,
                  onChanged: (_) {},
                  onSubmitted: (_) {},
                  decoration: const InputDecoration(),
                  suggestionEmojis: [
                    Emoji('😂', 'face with tears of joy lol'),
                    Emoji('🍭', 'lollipop'),
                  ],
                  suggestions: suggestions,
                  onStickerSelected: (sticker) => sent = sticker,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Die Übersetzungen laden erst nach dem ersten Bild.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(suggestions.isShowing, isFalse);
    await tester.enterText(find.byType(TextField), 'hi :lol');
    await settle(tester);
    expect(suggestions.isShowing, isTrue);
    // 🍭 (Treffer am Anfang), 😂, dann der Sticker.
    expect(find.text('lollipop'), findsOneWidget);
    expect(find.text('hund_lacht'), findsOneWidget);
    expect(find.text('hund_schlaeft'), findsNothing);

    ListTile tile(String text) => tester.widget<ListTile>(
      find.ancestor(of: find.text(text), matching: find.byType(ListTile)),
    );
    expect(tile('lollipop').tileColor, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(tile('lollipop').tileColor, isNull);
    expect(tile('face with tears of joy lol').tileColor, isNotNull);

    suggestions.selectHighlighted();
    await settle(tester);
    expect(controller.text, 'hi 😂 ');
    expect(suggestions.isShowing, isFalse);

    await tester.enterText(find.byType(TextField), 'na :lol');
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await settle(tester);
    suggestions.selectHighlighted();
    await settle(tester);
    expect(sent?.url.toString(), 'mxc://x/lacht');
    expect(controller.text, 'na ');
  });
}
