// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

// Messenger (Teilen): Vorschaubild der Auswahl „Teilen mit …“, hell und
// dunkel. Läuft nur mit Zielordner:
//   fvm flutter test --no-pub test/widgets/share_target_preview_test.dart \
//     --dart-define=SHARE_TARGET_PREVIEW=/pfad/zum/ordner
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/person_chat/share_target_sheet.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _out = String.fromEnvironment('SHARE_TARGET_PREVIEW');
const _fonts = String.fromEnvironment(
  'SHARE_TARGET_PREVIEW_FONTS',
  defaultValue: 'fvm/versions/3.50.3/bin/cache/artifacts/material_fonts',
);

Future<void> _loadFonts() async {
  final dir = _fonts.startsWith('/')
      ? _fonts
      : '${Platform.environment['HOME']}/$_fonts';
  Future<ByteData> bytes(String name) async =>
      ByteData.sublistView(File('$dir/$name').readAsBytesSync());
  await (FontLoader('Roboto')
        ..addFont(bytes('Roboto-Regular.ttf'))
        ..addFont(bytes('Roboto-Medium.ttf')))
      .load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(bytes('MaterialIcons-Regular.otf'))).load();
}

class _FakeMatrix extends MatrixState {
  final Client fake;
  final SharedPreferences fakeStore;
  _FakeMatrix(this.fake, this.fakeStore);
  @override
  Client get client => fake;
  @override
  SharedPreferences get store => fakeStore;
}

Future<Uint8List> _solid(Color color, {Color? second}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 96, 96), Paint()..color = color);
  if (second != null) {
    canvas.drawCircle(const Offset(64, 36), 22, Paint()..color = second);
  }
  final image = await recorder.endRecording().toImage(96, 96);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('Vorschau der Auswahl „Teilen mit …“', (tester) async {
    await tester.runAsync(_loadFonts);
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = (await tester.runAsync(
      () async => Client(
        'share_target_preview',
        database: await MatrixSdkDatabase.init(
          'share_target_preview',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    ))!;

    const colors = [
      Color(0xFF7FB3D5), // theme-ok: Testbild
      Color(0xFFE59866), // theme-ok: Testbild
      Color(0xFF82E0AA), // theme-ok: Testbild
      Color(0xFFC39BD3), // theme-ok: Testbild
      Color(0xFFF7DC6F), // theme-ok: Testbild
    ];
    final pngs = <Uint8List>[];
    final photos = <XFile>[];
    await tester.runAsync(() async {
      for (final c in colors) {
        pngs.add(await _solid(c));
      }
      Directory(_out).createSync(recursive: true);
      for (var i = 0; i < 4; i++) {
        final file = File('$_out/.foto_$i.png')
          ..writeAsBytesSync(
            await _solid(
              colors[(i + 2) % colors.length],
              second: colors[(i + 4) % colors.length],
            ),
          );
        photos.add(XFile(file.path, mimeType: 'image/png'));
        // Vor dem ersten Bauen laden: Was Image.file im Takt des Tests
        // anfängt, würde nie fertig.
        final image = ResizeImage(FileImage(file), width: 156);
        final done = Completer<void>();
        final stream = image.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener(
          (_, _) => done.complete(),
          onError: (e, _) => done.completeError(e),
        );
        stream.addListener(listener);
        await done.future;
        stream.removeListener(listener);
      }
    });

    var ts = 100000;
    Room room(String id, List<String> heroes, {String? name, bool? empty}) {
      final room = Room(
        id: RoomId(id),
        client: client,
        membership: Membership.join,
        summary: RoomSummary.fromJson({
          'm.heroes': heroes,
          'm.joined_member_count': heroes.length + 1,
        }),
      );
      if (name != null) {
        room.setState(
          Event.fromJson({
            'type': EventTypes.RoomName,
            'event_id': '\$name$id',
            'room_id': id,
            'sender': heroes.first,
            'state_key': '',
            'origin_server_ts': 0,
            'content': {'name': name},
          }, room),
        );
      }
      if (empty != true) {
        room.lastEvent = Event.fromJson({
          'type': EventTypes.Message,
          'event_id': '\$$id',
          'room_id': id,
          'sender': heroes.first,
          'origin_server_ts': ts -= 1000,
          'content': {'msgtype': MessageTypes.Text, 'body': 'Hallo'},
        }, room);
      }
      return room;
    }

    final people = <ContactPerson>[];
    final rooms = <Room>[];
    void person(
      String name,
      List<String> ghosts, {
      int? picture,
      String? email,
    }) {
      final p = ContactPerson.fromEntry(
        ContactBookEntry(
          id: name,
          displayName: name,
          phones: const [],
          emails: [?email],
          thumbnail: picture == null ? null : pngs[picture],
        ),
      );
      for (final g in ghosts) {
        final r = room('!${g.substring(1)}', [g]);
        rooms.add(r);
        p.chats.add(ContactChat.fromRoom(r)!);
      }
      people.add(p);
    }

    person('Anna Adler', ['@signal_anna:x', '@whatsapp_4917:x'], picture: 0);
    rooms.add(
      room('!familie:x', [
        '@whatsapp_1:x',
        '@whatsapp_2:x',
        '@whatsapp_3:x',
      ], name: 'Familie'),
    );
    person('Bernd Berg', ['@whatsapp_4930:x'], picture: 1);
    person('Clara Christ', ['@telegram_clara:x']);
    person('David Dorn', ['@signal_david:x', '@email_david:x'], picture: 2);
    person('Eva Engel', ['@whatsapp_4940:x'], picture: 3);
    rooms.add(
      room('!wandern:x', [
        '@signal_1:x',
        '@signal_2:x',
        '@signal_3:x',
        '@signal_4:x',
      ], name: 'Wandergruppe'),
    );
    person('Felix Fuchs', ['@discord_felix:x']);
    person('Greta Graf', ['@whatsapp_4950:x'], picture: 4);
    person('Hannes Hahn', ['@signal_hannes:x']);
    person('Ida Igel', ['@email_ida:x']);
    // Ohne Chat: nach Namen mitten in derselben Liste.
    person('Dana Dorn', [], picture: 1, email: 'dana@example.org');
    person('Karl Kurz', []);
    final index = ValueNotifier(
      PersonChatIndex.of(ContactIndex(people, const []), rooms: rooms),
    );

    final items = <ShareItem>[for (final p in photos) FileShareItem(p)];

    // Hoch genug für die ganze Liste bis zu den Kontakten ohne Chat.
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final brightness in Brightness.values) {
      final key = GlobalKey();
      await tester.pumpWidget(
        Provider<MatrixState>.value(
          value: _FakeMatrix(client, store),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: L10n.localizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            debugShowCheckedModeBanner: false,
            home: Builder(
              builder: (context) => Theme(
                data: FluffyThemes.buildTheme(
                  context,
                  brightness,
                  const Color(0xFF3B25B5), // theme-ok: Testfarbe
                ),
                child: RepaintBoundary(
                  key: key,
                  child: ShareTargetSheet(items: items, index: index),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final context = tester.element(find.byType(ShareTargetSheet));
      await tester.runAsync(() async {
        for (final png in pngs) {
          await precacheImage(MemoryImage(png), context);
        }
        for (final n in [
          'signal',
          'whatsapp',
          'telegram',
          'discord',
          'email',
        ]) {
          await precacheImage(AssetImage('assets/networks/$n.png'), context);
        }
      });
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$_out/share_target_${brightness.name}.png',
        ).writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
    // Uhren der Bilder ablaufen lassen.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }, skip: _out.isEmpty);
}
