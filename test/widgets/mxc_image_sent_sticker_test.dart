// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:convert';
import 'dart:typed_data';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/pages/chat/events/image_bubble.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Ein durchsichtiges Pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _LoggedInClient extends Client {
  _LoggedInClient(super.clientName, {required super.database});
  @override
  bool isLogged() => true;
}

class _StickerEvent extends Event {
  static int downloads = 0;

  _StickerEvent(Room room, String id, {String url = 'mxc://x/wave', String? tx})
    : super(
        room: room,
        eventId: EventId(id),
        senderId: UserId('@me:x'),
        type: EventTypes.Sticker,
        content: {'body': 'Claude winkt', 'url': url},
        originServerTs: DateTime(2026),
        unsigned: {'transaction_id': ?tx},
      );

  @override
  Future<MatrixFile> downloadAndDecryptAttachment({
    bool getThumbnail = false,
    Future<Uint8List> Function(Uri)? downloadCallback,
    bool fromLocalStoreOnly = false,
    bool skipScanner = false,
    void Function(int)? onDownloadProgress,
  }) async {
    downloads++;
    return MatrixFile(bytes: _png, name: 'sticker.png');
  }
}

/// Ein gesendeter Sticker blieb nach der Antwort des Servers beim Kreisel
/// stehen, bis man den Chat neu öffnete.
void main() {
  late Room room;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    _StickerEvent.downloads = 0;
    sqfliteFfiInit();
    final client = _LoggedInClient(
      'sent_sticker_test',
      database: await MatrixSdkDatabase.init(
        'sent_sticker_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    room = Room(
      id: RoomId('!chat:x'),
      client: client,
      membership: Membership.join,
    );
  });
  tearDown(() => MxcImage.clearCache('!chat:x'));

  Future<void> show(WidgetTester tester, Event event) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ImageBubble(event))),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('bleibt stehen, wenn die Event-ID vom Server kommt', (
    tester,
  ) async {
    await show(tester, _StickerEvent(room, r'$tx1', tx: 'tx1'));
    expect(find.byType(Image), findsOneWidget);

    await show(tester, _StickerEvent(room, r'$echt'));
    expect(find.byType(Image), findsOneWidget);
    expect(_StickerEvent.downloads, 1, reason: 'nicht noch einmal laden');
  });

  testWidgets('kommt auch, wenn die ID vor dem Bild wechselt', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ImageBubble(_StickerEvent(room, r'$tx2', tx: 'tx2')),
        ),
      ),
    );
    await show(tester, _StickerEvent(room, r'$echt2'));
    expect(find.byType(Image), findsOneWidget);
  });
}
