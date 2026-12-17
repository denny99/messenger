import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/pages/chat_list/compact_chat_list_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('isCompactChatListByWidth', () {
    test('Tablet-Modus (kein Spaltenmodus) ist nicht kompakt', () {
      expect(FluffyThemes.isCompactChatListByWidth(800), isFalse);
    });

    test('halbes 1080p-Fenster ist kompakt', () {
      expect(FluffyThemes.isCompactChatListByWidth(960), isTrue);
    });

    test('breites Fenster hat die volle Liste', () {
      expect(FluffyThemes.isCompactChatListByWidth(1400), isFalse);
    });
  });

  testWidgets('kompakte Zeile zeigt Name und Plakette, tippt', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: FluffyThemes.compactChatListWidth,
            child: CompactChatListTile(
              avatar: const SizedBox(),
              name: 'Carsten Pogede mit einem sehr langen Namen',
              unread: true,
              unreadBadge: const Text('3'),
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Carsten'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.textContaining('Carsten'));
    expect(tapped, isTrue);
  });
}
