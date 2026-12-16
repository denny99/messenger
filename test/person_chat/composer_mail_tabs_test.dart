// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/composer_widgets.dart';
import 'package:fluffychat/widgets/matrix.dart';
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

void main() {
  testWidgets(
    'Mail-Kanal: nur Emojis, Wechsel zurück bringt Sticker und GIFs',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = await SharedPreferences.getInstance();
      final client = await tester.runAsync(
        () async => Client(
          'composer_mail_tabs_test',
          database: await MatrixSdkDatabase.init(
            'composer_mail_tabs_test',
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

      Future<void> show({required bool mail}) async {
        await tester.pumpWidget(
          Provider<MatrixState>.value(
            value: _FakeMatrix(client, store),
            child: MaterialApp(
              localizationsDelegates: L10n.localizationsDelegates,
              supportedLocales: L10n.supportedLocales,
              home: Scaffold(
                body: ComposerEmojiPicker(
                  controller: TextEditingController(),
                  room: room,
                  onStickerSent: () {},
                  onChanged: () {},
                  showEmojis: true,
                  showStickersAndGifs: !mail,
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await show(mail: true);
      expect(find.text('GIFs'), findsNothing);
      expect(find.widgetWithText(Tab, 'Sticker'), findsNothing);
      expect(find.byType(Tab), findsOneWidget);

      await show(mail: false);
      expect(tester.takeException(), isNull);
      expect(find.byType(Tab), findsNWidgets(3));
      expect(find.text('GIFs'), findsOneWidget);
    },
  );
}
