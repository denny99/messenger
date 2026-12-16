// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/person_chat/chat_background.dart';
import 'package:fluffychat/person_chat/timeline_widgets.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    client = Client(
      'chat_background_test',
      database: await MatrixSdkDatabase.init(
        'chat_background_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  /// Legt Account-Daten an, wie sie [ChatBackgrounds.set] schreibt (ohne
  /// Server).
  void store(Map<String, Object?> content) {
    client.accountData[chatBackgroundsAccountDataType] = BasicEvent(
      type: chatBackgroundsAccountDataType,
      content: content,
    );
    ChatBackgrounds.notifyChanged();
  }

  tearDown(() async {
    client.accountData.remove(chatBackgroundsAccountDataType);
    await SeasonLook.setEnabled(false);
  });

  group('ChatBackground', () {
    test('übersteht den Weg durch die Account-Daten', () {
      for (final background in [
        const ChatBackground.none(),
        const ChatBackground.season(),
        const ChatBackground.season(Season.halloween),
        const ChatBackground.gradient(2),
        ChatBackground.image(Uri.parse('mxc://x/bild')),
      ]) {
        expect(ChatBackground.fromJson(background.toJson()), background);
      }
    });

    test('Unbekanntes wird ignoriert', () {
      expect(ChatBackground.fromJson(null), isNull);
      expect(ChatBackground.fromJson({'kind': 'video'}), isNull);
      expect(
        ChatBackground.fromJson({'kind': 'gradient', 'gradient': 9}),
        isNull,
      );
      expect(
        ChatBackground.fromJson({'kind': 'image', 'image': 'https://x/y'}),
        isNull,
      );
      // Unbekannte Saison: die gerade geltende.
      expect(
        ChatBackground.fromJson({'kind': 'season', 'season': 'monsun'}),
        const ChatBackground.season(),
      );
    });
  });

  group('ChatBackgrounds', () {
    test('steht unter jeder ID der Person, anderes bleibt', () {
      final content = ChatBackgrounds.contentWith(
        {
          'chats': {
            '@bob:x': {'kind': 'none'},
          },
          'version': 1,
        },
        ['@whatsapp_1:x', '@anna:x'],
        const ChatBackground.gradient(1),
      );
      expect(content['version'], 1);
      final chats = content['chats'] as Map;
      expect(
        chats.keys,
        unorderedEquals(['@bob:x', '@whatsapp_1:x', '@anna:x']),
      );
      expect(chats['@anna:x'], {'kind': 'gradient', 'gradient': 1});

      // Standard entfernt die Einträge der Person wieder.
      final reset = ChatBackgrounds.contentWith(content, [
        '@whatsapp_1:x',
        '@anna:x',
      ], null);
      expect((reset['chats'] as Map).keys, ['@bob:x']);
    });

    test('gefunden über irgendeine ID der Person, die kleinste gewinnt', () {
      store({
        'chats': {
          '@whatsapp_1:x': {'kind': 'season', 'season': 'winter'},
          '@anna:x': {'kind': 'gradient', 'gradient': 3},
        },
      });
      // Ein neuer Chat kam dazu: der Hintergrund bleibt.
      expect(
        ChatBackgrounds.of(client, ['@whatsapp_1:x', '@signal_9:x']),
        const ChatBackground.season(Season.winter),
      );
      // Zwei verschiedene: der der kleinsten ID.
      expect(
        ChatBackgrounds.of(client, ['@whatsapp_1:x', '@anna:x']),
        const ChatBackground.gradient(3),
      );
      expect(ChatBackgrounds.of(client, ['@bob:x']), isNull);
      expect(ChatBackgrounds.of(client, const []), isNull);
    });
  });

  testWidgets('eigener Hintergrund geht vor dem allgemeinen', (tester) async {
    const ids = ['@anna:x'];
    await SeasonLook.setEnabled(true);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: TimelineBackdrop(client, chatIds: ids),
      ),
    );
    // Ohne Eintrag: der Saison-Look aller Chats.
    expect(find.byType(SeasonSceneView), findsOneWidget);
    expect(TimelineBackdrop.isSet(client, chatIds: ids), isTrue);

    store({
      'chats': {
        '@anna:x': {'kind': 'gradient', 'gradient': 1},
      },
    });
    await tester.pump();
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(find.byType(SeasonSceneView), findsNothing);
    final view = tester.widget<ChatBackgroundView>(
      find.byType(ChatBackgroundView),
    );
    expect(view.background, const ChatBackground.gradient(1));
    // Andere Chats behalten den allgemeinen.
    expect(ChatBackgrounds.of(client, ['@bob:x']), isNull);
    expect(TimelineBackdrop.isSet(client, chatIds: ['@bob:x']), isTrue);

    // „Keiner“: nichts dahinter, die Blasen wie ohne Hintergrund.
    store({
      'chats': {
        '@anna:x': {'kind': 'none'},
      },
    });
    await tester.pump();
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(TimelineBackdrop.isSet(client, chatIds: ids), isFalse);
    expect(find.byType(SeasonSceneView), findsNothing);

    // Eine Szene auch bei ausgeschaltetem Saison-Look.
    await SeasonLook.setEnabled(false);
    store({
      'chats': {
        '@anna:x': {'kind': 'season', 'season': 'halloween'},
      },
    });
    await tester.pump();
    await tester.pump(Motion.medium);
    await tester.pump(Motion.medium);
    expect(
      tester.widget<SeasonSceneView>(find.byType(SeasonSceneView)).season,
      Season.halloween,
    );
    expect(TimelineBackdrop.isSet(client, chatIds: ids), isTrue);
    expect(TimelineBackdrop.isSet(client), isFalse);

    await tester.pumpWidget(const SizedBox());
  });
}
