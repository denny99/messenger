// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/sticker_picker_dialog.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Nur Client und Gerätespeicher, mehr liest der Picker nicht.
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
  testWidgets('Pillen je Paket filtern die Sticker, die Wahl bleibt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'sticker_pills_test',
        database: await MatrixSdkDatabase.init(
          'sticker_pills_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );

    final pack = BundledStickerPack.parse(
      '{"id": "claude", "display_name": "Claude", "avatar": "wave.webp", '
      '"attribution": null, "license": "Test", "stickers": ['
      '{"key": "wave", "body": "Claude winkt", "file": "wave.webp"}]}',
    );
    final stickerRoom = Room(
      id: RoomId('!sticker:x'),
      client: client!,
      membership: Membership.join,
    );
    stickerRoom.setState(
      StrippedStateEvent(
        type: roomEmotesEventType,
        stateKey: 'claude',
        senderId: UserId('@me:x'),
        content: buildRoomEmotesContent(
          pack,
          {'wave.webp': Uri.parse('mxc://x/wave')},
          {'wave.webp': 100},
        ),
      ),
    );
    final chat = Room(
      id: RoomId('!chat:x'),
      client: client,
      membership: Membership.join,
    );
    client.rooms.addAll([stickerRoom, chat]);
    client.accountData[emoteRoomsAccountDataType] = BasicEvent(
      type: emoteRoomsAccountDataType,
      content:
          mergeEmoteRooms(null, stickerRoom.id, [pack.id])
              as Map<String, Object?>,
    );
    client.accountData['im.ponies.user_emotes'] = BasicEvent(
      type: 'im.ponies.user_emotes',
      content: {
        'images': {
          'katze': {'url': 'mxc://x/katze'},
        },
      },
    );

    Future<void> pumpPicker() async {
      await tester.pumpWidget(
        Provider<MatrixState>.value(
          value: _FakeMatrix(client, store),
          child: MaterialApp(
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            home: Scaffold(
              body: StickerPickerDialog(
                key: UniqueKey(),
                room: chat,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    List<String> gridUris() => tester
        .widgetList<MxcImage>(
          find.descendant(
            of: find.byType(GridView),
            matching: find.byType(MxcImage),
          ),
        )
        .map((i) => i.uri.toString())
        .toList();

    await pumpPicker();
    expect(find.widgetWithText(ChoiceChip, 'Alle'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Meine Sticker'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Claude'), findsOneWidget);
    expect(gridUris().toSet(), {'mxc://x/katze', 'mxc://x/wave'});

    await tester.tap(find.widgetWithText(ChoiceChip, 'Claude'));
    await tester.pump();
    expect(gridUris(), ['mxc://x/wave']);

    // Neu geöffnet: der Filter ist noch da.
    await pumpPicker();
    expect(gridUris(), ['mxc://x/wave']);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Alle'));
    await tester.pump();
    expect(gridUris().toSet(), {'mxc://x/katze', 'mxc://x/wave'});
  });
}
