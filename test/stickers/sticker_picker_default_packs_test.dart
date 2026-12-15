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
  testWidgets('Pakete aus emote_rooms erscheinen mit Namen und animiert', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'sticker_picker_test',
        database: await MatrixSdkDatabase.init(
          'sticker_picker_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );

    // Der Sticker-Raum mit dem Paket „claude“, wie ihn
    // syncDefaultStickerPacks schreibt.
    final pack = BundledStickerPack.parse(
      '{"id": "claude", "display_name": "Claude", "avatar": "wave.webp", '
      '"attribution": null, "license": "Test", "stickers": ['
      '{"key": "wave", "body": "Claude winkt", "file": "wave.webp"}, '
      '{"key": "heart", "body": "Herz", "file": "heart.webp"}]}',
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
          {
            'wave.webp': Uri.parse('mxc://x/wave'),
            'heart.webp': Uri.parse('mxc://x/heart'),
          },
          {'wave.webp': 100, 'heart.webp': 200},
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

    // So liest der Picker die Pakete.
    final packs = chat.getImagePacks(ImagePackUsage.sticker);
    expect(packs.values.map((p) => p.pack.displayName), ['Claude']);

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: StickerPickerDialog(room: chat, onSelected: (_) {}),
          ),
        ),
      ),
    );
    // L10n lädt asynchron; die Bilder laden (ohne Anmeldung) nie fertig,
    // daher kein pumpAndSettle.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Claude'), findsWidgets);
    final images = tester
        .widgetList<MxcImage>(
          // Ohne das Paketbild (Avatar) neben dem Namen.
          find.descendant(
            of: find.byType(GridView),
            matching: find.byType(MxcImage),
          ),
        )
        .toList();
    expect(images.map((i) => i.uri.toString()), [
      'mxc://x/wave',
      'mxc://x/heart',
    ]);
    expect(images.every((i) => i.animated && !i.isThumbnail), isTrue);
  });
}
