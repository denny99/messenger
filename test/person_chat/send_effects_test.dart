// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:ui' as ui;

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:fluffychat/person_chat/send_effect_overlay.dart';
import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('SendEffectMatcher', () {
    final de = SendEffectMatcher.of(L10nDe());
    final en = SendEffectMatcher([L10nEn()]);

    test('deutsche Wendungen, ganze Wörter, Groß/klein egal', () {
      expect(de.match('Alles Gute zum Geburtstag!'), SendEffect.birthday);
      expect(de.match('alles gute, Anna'), SendEffect.birthday);
      expect(de.match('Frohes neues Jahr 2027'), SendEffect.newYear);
      expect(de.match('Guten   Rutsch!'), SendEffect.newYear);
      expect(de.match('FROHE WEIHNACHTEN'), SendEffect.christmas);
      expect(de.match('Frohe Ostern euch allen'), SendEffect.easter);
      expect(de.match('ich hab dich lieb'), SendEffect.love);
      expect(de.match('Gratuliere zur Prüfung'), SendEffect.congrats);
      expect(de.match('Vielen Dank für alles'), SendEffect.thanks);
      expect(de.match('Viel Glück morgen'), SendEffect.goodLuck);
      expect(de.match('Gute Besserung!'), SendEffect.getWell);
      expect(de.match('Prost!'), SendEffect.cheers);
      expect(de.match('Süßes oder Saures'), SendEffect.halloween);
      expect(de.match('pew pew'), SendEffect.lasers);
    });

    test('nur ganze Wörter', () {
      expect(de.match('Prostata'), isNull);
      expect(de.match('die Glückwunschkarte'), isNull);
      expect(de.match('danke'), isNull);
      expect(de.match('Bis morgen'), isNull);
      expect(de.match(''), isNull);
    });

    test('die längste Wendung gewinnt', () {
      expect(
        de.match('Herzlichen Glückwunsch zum Geburtstag'),
        SendEffect.birthday,
      );
      expect(
        de.match('Herzlichen Glückwunsch zur Hochzeit'),
        SendEffect.congrats,
      );
      expect(de.match('Zum Geburtstag viel Glück'), SendEffect.birthday);
      expect(de.match('Prosit Neujahr'), SendEffect.newYear);
    });

    test('Englisch gilt immer mit, Deutsch nur in Deutsch', () {
      expect(de.match('Happy new year!'), SendEffect.newYear);
      expect(de.match('merry christmas'), SendEffect.christmas);
      expect(en.match('Happy Birthday, Bob'), SendEffect.birthday);
      expect(en.match('Thank you so much'), SendEffect.thanks);
      expect(en.match('good luck tomorrow'), SendEffect.goodLuck);
      expect(en.match('Alles Gute'), isNull);
    });

    test('Emojis in jeder Sprache, Wendungen vor Emojis', () {
      expect(en.match('🎄'), SendEffect.christmas);
      expect(en.match('du ❤️'), SendEffect.love);
      expect(en.match('❤'), SendEffect.love);
      expect(en.match('🍀🍀'), SendEffect.goodLuck);
      expect(en.match('ok 👍'), isNull);
      expect(de.match('Frohe Ostern 🎄'), SendEffect.easter);
    });
  });

  group('Ereignisse', () {
    late Client client;
    late Room room;
    setUpAll(() async {
      client = Client(
        'send_effects_test',
        database: await MatrixSdkDatabase.init(
          'send_effects_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
      room = Room(id: RoomId('!a:x'), client: client);
    });

    var counter = 0;
    Event event(
      Map<String, Object?> content, {
      String type = EventTypes.Message,
      DateTime? at,
      EventStatus status = EventStatus.synced,
    }) => Event(
      type: type,
      content: content,
      eventId: EventId('\$e${counter++}'),
      senderId: UserId('@other:x'),
      originServerTs: at ?? DateTime.now(),
      room: room,
      status: status,
    );

    final de = SendEffectMatcher.of(L10nDe());

    test('Text, Sticker; keine Bearbeitung, kein Hinweis', () {
      expect(
        sendEffectOf(event({'msgtype': 'm.text', 'body': 'Frohes Neues'}), de),
        SendEffect.newYear,
      );
      expect(
        sendEffectOf(
          event({
            'body': 'Katze: Alles Gute!',
            'url': 'mxc://x/y',
          }, type: EventTypes.Sticker),
          de,
        ),
        SendEffect.birthday,
      );
      expect(
        sendEffectOf(event({'msgtype': 'm.notice', 'body': 'Prost'}), de),
        isNull,
      );
      expect(
        sendEffectOf(
          event({
            'msgtype': 'm.text',
            'body': '* Prost',
            'm.new_content': {'msgtype': 'm.text', 'body': 'Prost'},
            'm.relates_to': {'rel_type': 'm.replace', 'event_id': r'$x'},
          }),
          de,
        ),
        isNull,
      );
    });

    test('nur live oben eingefügte, junge Nachrichten', () {
      final now = DateTime.now();
      final fresh = event({'msgtype': 'm.text', 'body': 'Prost'}, at: now);
      final older = event({
        'msgtype': 'm.text',
        'body': 'hallo',
      }, at: now.subtract(const Duration(minutes: 1)));
      final timeline = Timeline(
        room: room,
        chunk: TimelineChunk(events: [fresh, older]),
      );
      expect(liveInsertedEvent(timeline, 0, now: now), fresh);
      expect(liveInsertedEvent(timeline, 1, now: now), isNull);
      expect(
        liveInsertedEvent(
          timeline,
          0,
          now: now.add(sendEffectMaxAge + const Duration(seconds: 1)),
        ),
        isNull,
      );
      // Die erste Seite eines leeren Verlaufs zählt nicht.
      final single = Timeline(
        room: room,
        chunk: TimelineChunk(events: [fresh]),
      );
      expect(liveInsertedEvent(single, 0, now: now), isNull);
    });
  });

  group('SendEffectController', () {
    test('je Nachricht nur einmal', () {
      final controller = SendEffectController();
      expect(controller.play(SendEffect.love, keys: [r'$a', 'txn']), isTrue);
      expect(controller.play(SendEffect.love, keys: [r'$a']), isFalse);
      expect(controller.play(SendEffect.love, keys: [null, 'txn']), isFalse);
      expect(controller.play(SendEffect.love, keys: [r'$b']), isTrue);
      // Ohne Schlüssel (Menü „Effekt abspielen“) immer.
      expect(controller.play(SendEffect.love), isTrue);
      expect(controller.play(SendEffect.love), isTrue);
    });
  });

  group('SendEffectOverlay', () {
    Widget app(
      SendEffectController controller, {
      bool reduced = false,
    }) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Colors.transparent)),
            Positioned.fill(child: SendEffectOverlay(controller: controller)),
          ],
        ),
      ),
    );

    Finder painter() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is SendEffectPainter,
    );

    testWidgets('spielt einmal und verschwindet wieder', (tester) async {
      final controller = SendEffectController();
      await tester.pumpWidget(app(controller));
      expect(painter(), findsNothing);
      controller.play(SendEffect.birthday, keys: [r'$a']);
      await tester.pump();
      expect(painter(), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(painter(), findsOneWidget);
      // Nimmt keine Tipps an.
      expect(
        find.ancestor(of: painter(), matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      await tester.pump(SendEffect.birthday.duration);
      await tester.pump();
      expect(painter(), findsNothing);
      expect(controller.current, isNull);
      // Dieselbe Nachricht noch einmal: nichts.
      controller.play(SendEffect.birthday, keys: [r'$a']);
      await tester.pump();
      expect(painter(), findsNothing);
    });

    testWidgets('nichts bei „Bewegung reduzieren“', (tester) async {
      final controller = SendEffectController();
      await tester.pumpWidget(app(controller, reduced: true));
      controller.play(SendEffect.newYear);
      await tester.pump();
      expect(painter(), findsNothing);
      expect(controller.current, isNull);
    });

    test('jeder Effekt zeichnet ohne Fehler', () {
      for (final effect in SendEffect.values) {
        for (final dark in [false, true]) {
          for (final t in [0.01, 0.3, 0.6, 0.95]) {
            final recorder = ui.PictureRecorder();
            paintSendEffect(
              Canvas(recorder),
              const Size(390, 700),
              effect,
              t,
              dark: dark,
            );
            recorder.endRecording().dispose();
          }
        }
      }
    });
  });
}
