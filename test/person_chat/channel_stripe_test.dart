// ignore_for_file: depend_on_referenced_packages, implementation_imports

import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/person_chat/channel_colors.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Nur der Client: Message liest `Matrix.of(context).client`.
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
    client = Client(
      'channel_stripe_test',
      database: await MatrixSdkDatabase.init(
        'channel_stripe_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  ContactChat chatIn(ChatNetwork network, String id) => ContactChat(
    network: network,
    room: Room(id: RoomId('!$id:x'), client: client),
    userId: '@${network.ghostPrefix ?? 'anna'}_$id:x',
    name: 'Anna',
  );

  PersonChat personWith(List<ContactChat> chats) =>
      PersonChat('anna', ContactPerson.fromChat(chats.first), chats);

  group('Streifen nur bei mehreren Netzen', () {
    test('ein Netz: kein Streifen', () {
      expect(
        showChannelStripes(
          personWith([chatIn(ChatNetwork.whatsapp, 'a')]),
          enabled: true,
        ),
        isFalse,
      );
    });

    test('zwei Chats im selben Netz zählen als eins', () {
      expect(
        showChannelStripes(
          personWith([
            chatIn(ChatNetwork.whatsapp, 'a'),
            chatIn(ChatNetwork.whatsapp, 'b'),
          ]),
          enabled: true,
        ),
        isFalse,
      );
    });

    test('zwei Netze: Streifen, außer die Einstellung ist aus', () {
      final chat = personWith([
        chatIn(ChatNetwork.whatsapp, 'a'),
        chatIn(ChatNetwork.signal, 'b'),
      ]);
      expect(showChannelStripes(chat, enabled: true), isTrue);
      expect(showChannelStripes(chat, enabled: false), isFalse);
      // Voreinstellung: an.
      expect(showChannelStripes(chat), isTrue);
    });
  });

  test('jedes Netz hat seine Farbe, in hell und dunkel', () {
    for (final brightness in Brightness.values) {
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.seedChoices.first,
          brightness: brightness,
        ),
      );
      final colors = theme.appColors;
      expect(channelColor(theme, ChatNetwork.whatsapp), colors.networkWhatsapp);
      expect(channelColor(theme, ChatNetwork.signal), colors.networkSignal);
      expect(
        channelColor(theme, ChatNetwork.email),
        theme.colorScheme.tertiary,
      );
      expect(
        channelColor(theme, ChatNetwork.matrix),
        theme.colorScheme.primary,
      );
      // Die Marken bleiben unterscheidbar.
      final brands = {
        for (final n in [
          ChatNetwork.whatsapp,
          ChatNetwork.signal,
          ChatNetwork.telegram,
          ChatNetwork.discord,
          ChatNetwork.googleChat,
          ChatNetwork.steam,
          ChatNetwork.teamspeak,
          ChatNetwork.claudeCode,
        ])
          channelColor(theme, n),
      };
      expect(brands, hasLength(8));
    }
  });

  testWidgets('Blase zeigt den Streifen in der Farbe des Netzes', (
    tester,
  ) async {
    final room = Room(
      id: RoomId('!s:x'),
      client: client,
      membership: Membership.join,
    );
    final event = Event(
      type: EventTypes.Message,
      content: {'msgtype': MessageTypes.Text, 'body': 'Hallo'},
      eventId: EventId('\$s1'),
      senderId: UserId('@other:x'),
      originServerTs: DateTime(2026, 12, 15, 10, 30),
      room: room,
      status: EventStatus.synced,
    );
    final scroll = ScrollController();
    addTearDown(scroll.dispose);

    Future<void> pump(Color? color) => tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          theme: ThemeData(brightness: Brightness.dark),
          home: Scaffold(
            body: ListView(
              controller: scroll,
              children: [
                Message(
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
                  colors: const [Colors.blue, Colors.green],
                  channelColor: color,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Color? stripeColor() {
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(ChannelStripe),
          matching: find.byType(AnimatedContainer),
        ),
      );
      return (container.decoration as BoxDecoration?)?.color;
    }

    const green = Colors.green;
    await pump(green);
    await tester.pump(const Duration(milliseconds: 500));
    final stripe = tester.widget<ChannelStripe>(find.byType(ChannelStripe));
    expect(stripe.color, green);
    expect(stripe.ownMessage, isFalse);
    // Dunkel und fremde Blase: die Farbe unverändert.
    expect(stripeColor(), green);
    // Der Streifen sitzt links, an der Außenkante der fremden Blase.
    final positioned = tester.widget<Positioned>(
      find.descendant(
        of: find.byType(ChannelStripe),
        matching: find.byType(Positioned),
      ),
    );
    expect(positioned.left, ChannelStripe.inset);
    expect(positioned.right, isNull);
    expect(positioned.width, ChannelStripe.width);

    // Ohne Netzfarbe bleibt der Streifen unsichtbar.
    await pump(null);
    await tester.pump(const Duration(milliseconds: 500));
    expect(stripeColor()?.a, 0);

    // Absenderbild und Zeitgeber des Tests auslaufen lassen.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
  });

  test('theme-Erweiterung lerpt die Netzfarben mit', () {
    final light = AppColors.from(
      ColorScheme.fromSeed(seedColor: AppColors.seedChoices.first),
      Brightness.light,
    );
    final dark = AppColors.from(
      ColorScheme.fromSeed(
        seedColor: AppColors.seedChoices.first,
        brightness: Brightness.dark,
      ),
      Brightness.dark,
    );
    expect(light.networkWhatsapp, isNot(dark.networkWhatsapp));
    expect(light.lerp(dark, 1).networkWhatsapp, dark.networkWhatsapp);
  });
}
