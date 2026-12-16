// ignore_for_file: depend_on_referenced_packages, implementation_imports

// Messenger (Netzfarbe, Hintergrund je Chat): Vorschaubild von Blasen mit
// Netz-Streifen (ohne und mit eigenem Hintergrund) und der Auswahl
// „Hintergrund für diesen Chat“, hell und dunkel. Läuft nur mit Zielordner:
//   fvm flutter test --no-pub test/widgets/channel_stripe_preview_test.dart \
//     --dart-define=CHANNEL_PREVIEW=/pfad/zum/ordner
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/person_chat/channel_colors.dart';
import 'package:fluffychat/person_chat/chat_background.dart';
import 'package:fluffychat/person_chat/chat_background_sheet.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _out = String.fromEnvironment('CHANNEL_PREVIEW');
const _fonts = String.fromEnvironment(
  'CHANNEL_PREVIEW_FONTS',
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

/// Ein Client, der „ich“ ist, damit eigene Blasen rechts stehen.
class _MeClient extends Client {
  _MeClient(super.name, {required super.database});
  @override
  UserId? get userID => UserId('@me:x');
}

class _FakeMatrix extends MatrixState {
  final Client fake;
  _FakeMatrix(this.fake);
  @override
  Client get client => fake;
}

void main() {
  late Client client;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    client = _MeClient(
      'channel_stripe_preview',
      database: await MatrixSdkDatabase.init(
        'channel_stripe_preview',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  testWidgets('Vorschau Netz-Streifen und Hintergrund-Auswahl', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(1460, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final room = Room(
      id: RoomId('!p:x'),
      client: client,
      membership: Membership.join,
    );
    // Eigene Blasen brauchen einen Scrollable darüber (BubbleBackground),
    // je Spalte einen eigenen.
    final scrolls = [ScrollController(), ScrollController()];
    addTearDown(() {
      for (final s in scrolls) {
        s.dispose();
      }
    });
    client.accountData[chatBackgroundsAccountDataType] = BasicEvent(
      type: chatBackgroundsAccountDataType,
      content: ChatBackgrounds.contentWith(null, [
        '@anna:x',
      ], const ChatBackground.gradient(1)),
    );

    final lines = [
      (ChatNetwork.whatsapp, '@whatsapp_49157:x', 'Bist du heute Abend da?'),
      (ChatNetwork.whatsapp, '@me:x', 'Ja, so gegen acht.'),
      (
        ChatNetwork.signal,
        '@signal_anna:x',
        'Schick mir die Adresse per Signal',
      ),
      (ChatNetwork.signal, '@me:x', 'Hauptstraße 12, zweiter Stock'),
      (ChatNetwork.email, '@email_anna:x', 'Anbei die Unterlagen als PDF.'),
      (ChatNetwork.matrix, '@me:x', 'Danke, schaue ich mir an!'),
      (ChatNetwork.telegram, '@telegram_7:x', 'Kurzer Gruß aus Telegram'),
      (ChatNetwork.discord, '@me:x', 'Und einmal über Discord'),
    ];

    Widget bubbles(BuildContext context, ScrollController scroll) {
      final theme = Theme.of(context);
      return ListView(
        controller: scroll,
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (i, (network, sender, body)) in lines.indexed)
            Builder(
              builder: (context) {
                final event = Event(
                  type: EventTypes.Message,
                  content: {'msgtype': MessageTypes.Text, 'body': body},
                  eventId: EventId('\$p$i'),
                  senderId: UserId(sender),
                  originServerTs: DateTime(2026, 12, 15, 10, i),
                  room: room,
                  status: EventStatus.synced,
                );
                return Message(
                  event,
                  timeline: Timeline(
                    room: room,
                    chunk: TimelineChunk(events: [event]),
                  ),
                  bigEmojis: const {},
                  onSelect: (_) {},
                  onInfoTab: (_) {},
                  scrollToEventId: (_) {},
                  onSwipe: () {},
                  onMention: () {},
                  onEdit: () {},
                  enterThread: null,
                  singleSelected: false,
                  scrollController: scroll,
                  colors: [theme.secondaryBubbleColor, theme.bubbleColor],
                  channelColor: channelColor(theme, network),
                );
              },
            ),
        ],
      );
    }

    for (final brightness in Brightness.values) {
      final key = GlobalKey();
      await tester.pumpWidget(
        Provider<MatrixState>.value(
          value: _FakeMatrix(client),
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
                child: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(disableAnimations: true),
                    child: RepaintBoundary(
                      key: key,
                      child: Scaffold(
                        body: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 470,
                              child: bubbles(context, scrolls[0]),
                            ),
                            SizedBox(
                              width: 470,
                              height: 900,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ChatBackgroundView(
                                      client,
                                      const ChatBackground.gradient(1),
                                    ),
                                  ),
                                  bubbles(context, scrolls[1]),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Material(
                                  elevation: 4,
                                  borderRadius: BorderRadius.circular(18),
                                  color: Theme.of(
                                    context,
                                  ).scaffoldBackgroundColor,
                                  clipBehavior: Clip.hardEdge,
                                  child: ChatBackgroundChooser(
                                    client: client,
                                    chatIds: const ['@anna:x'],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final context = tester.element(find.byType(Scaffold));
      await tester.runAsync(() async {
        for (final season in Season.values) {
          await precacheImage(
            AssetImage('assets/logo/seasons/png/${season.name}.png'),
            context,
          );
        }
      });
      await tester.pump(const Duration(milliseconds: 500));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(_out).createSync(recursive: true);
        File(
          '$_out/channel_stripes_${brightness.name}.png',
        ).writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  }, skip: _out.isEmpty);
}
