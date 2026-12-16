// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:convert';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/pages/chat/events/image_bubble.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  // Ohne Ersatz für `downloadAndDecryptAttachment`: Solange das Ereignis
  // unterwegs ist, sucht das SDK die Datei nur im lokalen Zwischenspeicher.
  // Ein Sticker aus einem Paket und ein weitergeleitetes Bild liegen aber
  // schon auf dem Server.
  for (final (name, type, content) in [
    ('Sticker', EventTypes.Sticker, {'body': 'Claude winkt'}),
    (
      'weitergeleitetes Bild',
      EventTypes.Message,
      {'msgtype': 'm.image', 'body': 'a.png', 'filename': 'a.png'},
    ),
  ]) {
    testWidgets('$name ist schon beim Senden zu sehen und bleibt', (
      tester,
    ) async {
      final client = room.client;
      client.homeserver = Uri.parse('https://x');
      client.httpClient = MockClient((request) async {
        if (request.url.path.endsWith('/versions')) {
          return http.Response('{"versions":["v1.11"]}', 200);
        }
        return http.Response.bytes(_png, 200);
      });
      final cancelled = <String>[];
      final sub = client.onCancelSendEvent.stream.listen(cancelled.add);
      addTearDown(sub.cancel);

      Event event(String id, EventStatus status) => Event(
        room: room,
        eventId: EventId(id),
        senderId: UserId('@me:x'),
        type: type,
        content: {...content, 'url': 'mxc://x/wave'},
        originServerTs: DateTime.now(),
        unsigned: {'transaction_id': 'tx3'},
        status: status,
      );

      // Der unscharfe Platzhalter ist auch ein Image: an den Daten erkennen.
      final realImage = find.byWidgetPredicate((w) {
        final image = w is Image ? w.image : null;
        return image is MemoryImage && listEquals(image.bytes, _png);
      });

      Future<void> showReal(Event event) async {
        await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: ImageBubble(event))),
        );
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await showReal(event('tx3', EventStatus.sending));
      expect(tester.takeException(), isNull);
      expect(realImage, findsOneWidget);
      expect(cancelled, isEmpty);

      await showReal(event(r'$echt3', EventStatus.synced));
      expect(realImage, findsOneWidget);
    });
  }
}
