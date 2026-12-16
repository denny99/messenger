// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/sticker_panel.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/panel_chrome.dart';
import 'package:flutter/services.dart';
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
  group('Zuklappen', () {
    final items = List.generate(12, (i) => i);

    test('passt alles, wird nichts verborgen', () {
      final r = collapseStickers(items.take(10).toList(), columns: 5);
      expect(r.shown.length, 10);
      expect(r.hidden, 0);
    });

    test('sonst zwei Reihen, das letzte Feld ist „+N“', () {
      final r = collapseStickers(items, columns: 5);
      expect(r.shown, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
      expect(r.hidden, 3);
    });

    test('„Sticker erstellen“ belegt ein Feld', () {
      final r = collapseStickers(items, columns: 5, leading: 1);
      expect(r.shown.length, 8);
      expect(r.hidden, 4);
      expect(
        collapseStickers(items.take(9).toList(), columns: 5, leading: 1).hidden,
        0,
      );
    });
  });

  test('Pakete in Dennys Reihenfolge, Emoji-Pakete zuletzt', () {
    String room(String id) => 'omnigram-sticker-$id-abcdef-family-price-de';
    expect(
      sortStickerPacks([
        room('noto'),
        room('cats'),
        'fremd',
        room('claude'),
        room('fluent'),
        room('gaming'),
        room('poolmeier'),
        room('deltastone'),
      ]),
      [
        room('deltastone'),
        room('poolmeier'),
        room('gaming'),
        room('claude'),
        room('cats'),
        'fremd',
        room('fluent'),
        room('noto'),
      ],
    );
  });

  test('Suche über Kurzname und Beschreibung, jede Datei einmal', () {
    final a = ImagePackContent.fromJson({
      'images': {
        'katze': {'url': 'mxc://x/katze'},
        'hund': {'url': 'mxc://x/hund', 'body': 'Hund mit Katze'},
        'maus': {'url': 'mxc://x/maus'},
      },
    });
    final b = ImagePackContent.fromJson({
      'images': {
        'katze_kopie': {'url': 'mxc://x/katze'},
      },
    });
    expect(searchStickers([a, b], ' KATZE ').map((e) => e.key), [
      'katze',
      'hund',
    ]);
  });

  testWidgets('Abschnitte mit „Sticker erstellen“ und „+N“, Suche flach', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'sticker_panel_test',
        database: await MatrixSdkDatabase.init(
          'sticker_panel_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final chat = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    client.rooms.add(chat);
    client.accountData['im.ponies.user_emotes'] = BasicEvent(
      type: 'im.ponies.user_emotes',
      content: {
        'images': {
          for (var i = 0; i < 12; i++) 'meins$i': {'url': 'mxc://x/meins$i'},
        },
      },
    );

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: StickerPanel(room: chat, onSelected: (_) {}),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    int stickers() => find
        .byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('sticker_'),
        )
        .evaluate()
        .length;

    expect(find.text('Meine Sticker'), findsWidgets);
    expect(find.text('Sticker erstellen'), findsOneWidget);
    expect(find.text('Verwalten'), findsOneWidget);
    // 5 Spalten, 2 Reihen: „Sticker erstellen“, 8 Sticker, „+4“.
    expect(stickers(), 8);
    expect(find.text('+4'), findsOneWidget);

    await tester.tap(find.text('+4'));
    await tester.pump();
    expect(stickers(), 12);
    expect(find.text('+4'), findsNothing);

    await tester.enterText(find.byType(TextField), 'meins1');
    await tester.pump();
    // Abschnitte und Suche blenden über.
    await tester.pump(Motion.fast);
    await tester.pump(Motion.fast);
    // meins1, meins10, meins11
    expect(stickers(), 3);
    expect(find.text('Sticker erstellen'), findsNothing);
  });

  testWidgets('Tipp auf ein Paket unten springt hin und klappt es auf', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'sticker_panel_jump_test',
        database: await MatrixSdkDatabase.init(
          'sticker_panel_jump_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final chat = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    client.rooms.add(chat);
    client.accountData['im.ponies.user_emotes'] = BasicEvent(
      type: 'im.ponies.user_emotes',
      content: {
        'images': {
          for (var i = 0; i < 12; i++) 'meins$i': {'url': 'mxc://x/meins$i'},
        },
      },
    );
    for (final id in ['erstes', 'zweites']) {
      chat.setState(
        StrippedStateEvent(
          type: 'im.ponies.room_emotes',
          stateKey: id,
          senderId: UserId('@a:x'),
          content: {
            'pack': {
              'display_name': 'Paket $id',
              'usage': ['sticker'],
            },
            'images': {
              for (var i = 0; i < 12; i++) '$id$i': {'url': 'mxc://x/$id$i'},
            },
          },
        ),
      );
    }

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: StickerPanel(room: chat, onSelected: (_) {}),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final list = tester.getRect(find.byType(SingleChildScrollView));
    bool inView(Finder f) {
      final r = tester.getRect(f);
      return r.top >= list.top - 1 && r.top < list.bottom;
    }

    final header = find.text('Paket zweites');
    expect(inView(header), isFalse);
    // Je Paket 9 Sticker und „+3“ (ohne „Sticker erstellen“).
    expect(find.text('+3'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Paket zweites'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(inView(header), isTrue);
    // Nur das gewählte Paket ist aufgeklappt.
    expect(find.text('+3'), findsOneWidget);
  });

  group('Pfeiltasten im Raster', () {
    // Reihe 0: „Sticker erstellen“ (übersprungen) und vier Sticker,
    // Reihe 1: fünf Felder, Reihe 2: zwei.
    final rows = [
      [false, true, true, true, true],
      [true, true, true, true, true],
      [true, true],
    ];

    test('↓ ohne Markierung nimmt das erste Feld, ↑ lässt die Suche', () {
      expect(stepGridCursor(rows, null, dy: 1), (0, 1));
      expect(stepGridCursor(rows, null, dx: 1), (0, 1));
      expect(stepGridCursor(rows, null, dy: -1), isNull);
      expect(stepGridCursor(rows, (0, 3), dy: -1), isNull);
    });

    test('↑/↓ halten die Spalte so gut es geht', () {
      expect(stepGridCursor(rows, (0, 3), dy: 1), (1, 3));
      expect(stepGridCursor(rows, (1, 4), dy: 1), (2, 1));
      expect(stepGridCursor(rows, (1, 0), dy: -1), (0, 1));
      expect(stepGridCursor(rows, (2, 0), dy: 1), (2, 0));
    });

    test('←/→ laufen über Reihen hinweg und bleiben am Rand stehen', () {
      expect(stepGridCursor(rows, (0, 4), dx: 1), (1, 0));
      expect(stepGridCursor(rows, (1, 0), dx: -1), (0, 4));
      expect(stepGridCursor(rows, (0, 1), dx: -1), (0, 1));
      expect(stepGridCursor(rows, (2, 1), dx: 1), (2, 1));
    });
  });

  testWidgets('Am Desktop: Pfeiltasten wählen, Enter schickt', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'sticker_panel_keys_test',
        database: await MatrixSdkDatabase.init(
          'sticker_panel_keys_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final chat = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    client.rooms.add(chat);
    client.accountData['im.ponies.user_emotes'] = BasicEvent(
      type: 'im.ponies.user_emotes',
      content: {
        'images': {
          for (var i = 0; i < 12; i++) 'meins$i': {'url': 'mxc://x/meins$i'},
        },
      },
    );
    final sent = <String>[];

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: StickerPanel(
              room: chat,
              autofocus: true,
              onSelected: (sticker) => sent.add(sticker.url.toString()),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 200));
    }

    // Reihe 0: „Sticker erstellen“, meins0–3; Reihe 1: meins4–7, „+4“.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(sent, ['mxc://x/meins6']);

    // ↑ über die erste Reihe hinaus: nichts markiert, Enter tut nichts.
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    expect(sent, ['mxc://x/meins6']);

    // „+4“ mit Enter klappt auf, an seiner Stelle steht dann meins8.
    await press(LogicalKeyboardKey.arrowDown);
    for (var i = 0; i < 8; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    await press(LogicalKeyboardKey.enter);
    expect(find.text('+4'), findsNothing);
    await press(LogicalKeyboardKey.enter);
    expect(sent.last, 'mxc://x/meins8');

    // Suchen und Enter schickt den ersten Treffer.
    await tester.enterText(find.byType(TextField), 'meins1');
    await tester.pump();
    await press(LogicalKeyboardKey.enter);
    expect(sent.last, 'mxc://x/meins1');
  });
}
