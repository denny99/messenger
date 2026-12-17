// ignore_for_file: depend_on_referenced_packages, implementation_imports

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/person_chat/message_actions.dart';
import 'package:fluffychat/person_chat/message_context_menu.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const other = '@other:x';

/// Nur der Client: Message liest `Matrix.of(context).client`.
class _FakeMatrix extends MatrixState {
  final Client fake;
  _FakeMatrix(this.fake);
  @override
  Client get client => fake;
}

/// Hält die Mehrfachauswahl wie die Personen-Chat-Seite.
class _Harness extends StatefulWidget {
  final Event event;
  final Timeline timeline;
  const _Harness(this.event, this.timeline);
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final selected = <Event>[];
  final scroll = ScrollController();

  void toggle(Event e) => setState(() {
    if (!selected.remove(e)) selected.add(e);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      controller: scroll,
      children: [
        Message(
          widget.event,
          timeline: widget.timeline,
          bigEmojis: const {},
          onSelect: toggle,
          onInfoTab: (_) {},
          scrollToEventId: (_) {},
          onSwipe: () {},
          onMention: () {},
          onEdit: () {},
          enterThread: null,
          longPressSelect: selected.isNotEmpty,
          selected: selected.contains(widget.event),
          singleSelected: selected.length == 1,
          scrollController: scroll,
          colors: const [Colors.blue, Colors.green],
          onContextMenu: (anchor, {reactionsOnly = false}) => openMessageMenu(
            context,
            event: widget.event,
            anchor: anchor,
            myUserId: widget.event.room.client.userID,
            timelineOf: (_) => widget.timeline,
            onReply: (_) {},
            onEdit: (_) {},
            onSelect: toggle,
            reactionsOnly: reactionsOnly,
          ),
        ),
      ],
    ),
  );
}

void main() {
  late Client client;
  late Room room;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'message_context_menu_test',
      database: await MatrixSdkDatabase.init(
        'message_context_menu_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
    room = Room(
      id: RoomId('!a:x'),
      client: client,
      membership: Membership.join,
    );
  });

  Event message() => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': 'Hallo Welt'},
    eventId: EventId('\$m1'),
    senderId: UserId(other),
    originServerTs: DateTime(2026, 12, 15, 10, 30),
    room: room,
    status: EventStatus.synced,
  );

  Future<_HarnessState> pump(WidgetTester tester) async {
    final event = message();
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: [event]),
    );
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: _Harness(event, timeline),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Das Absenderbild fragt den (nicht vorhandenen) Server; dessen
    // Zeitüberschreitung abwarten.
    await tester.pump(const Duration(seconds: 11));
    return tester.state<_HarnessState>(find.byType(_Harness));
  }

  final bubble = find.text('Hallo Welt');

  testWidgets('Tippen wählt nichts aus und öffnet nichts', (tester) async {
    final state = await pump(tester);
    await tester.tap(bubble);
    await tester.pumpAndSettle();
    expect(state.selected, isEmpty);
    expect(find.text('Auswählen'), findsNothing);
    expect(find.byIcon(Icons.circle_outlined), findsNothing);
  });

  testWidgets('langes Drücken öffnet das Menü mit Reaktionen', (tester) async {
    await pump(tester);
    await tester.longPress(bubble);
    await tester.pumpAndSettle();
    expect(find.text('Kopieren'), findsOneWidget);
    expect(find.text('Auswählen'), findsOneWidget);
    expect(find.text('Info'), findsOneWidget);
    for (final emoji in messageQuickReactions) {
      expect(find.text(emoji), findsOneWidget);
    }
    // Außerhalb tippen schließt es.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Kopieren'), findsNothing);
  });

  testWidgets('Rechtsklick öffnet das Menü', (tester) async {
    await pump(tester);
    await tester.tap(bubble, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Weiterleiten'), findsOneWidget);
    expect(find.text('Auswählen'), findsOneWidget);
  });

  testWidgets('„Auswählen“ startet die Mehrfachauswahl, Tippen schaltet um', (
    tester,
  ) async {
    final state = await pump(tester);
    await tester.tap(bubble, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auswählen'));
    await tester.pumpAndSettle();
    expect(state.selected, hasLength(1));
    expect(find.text('Auswählen'), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    // Keine eingeschobene Reaktionszeile mehr.
    expect(find.byIcon(Icons.add_reaction_outlined), findsNothing);

    // Die Zeile liegt jetzt unter der Tipp-Fläche der Auswahl.
    await tester.tap(bubble, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(state.selected, isEmpty);
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });

  testWidgets('Überfahren zeigt Knöpfe, „Mehr“ öffnet das Menü', (
    tester,
  ) async {
    await pump(tester);
    final more = find.byTooltip('Mehr');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final before = tester.getRect(bubble);
    await mouse.moveTo(tester.getCenter(bubble));
    await tester.pumpAndSettle();
    // Nichts verschiebt sich beim Einblenden.
    expect(tester.getRect(bubble), before);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Auswählen'), findsOneWidget);
  });

  testWidgets('Touch-Ebene: Reaktionen über, Einträge unter der Blase', (
    tester,
  ) async {
    const rect = Rect.fromLTWH(20, 300, 200, 60);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showMessageContextMenu(
                  context,
                  anchor: const MessageMenuAnchor(
                    position: Offset(50, 320),
                    bubbleRect: rect,
                    touch: true,
                  ),
                  entries: [
                    MessageMenuEntry(Icons.reply, 'Antworten', () {}),
                    MessageMenuEntry(
                      Icons.delete_outline,
                      'Löschen',
                      () {},
                      destructive: true,
                    ),
                  ],
                  onReact: (_) async {},
                ),
                child: const Text('öffnen'),
              ),
            ),
          ),
        ),
      ),
    );
    // Übersetzungen laden asynchron.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('👍')).dy, lessThan(rect.top));
    expect(tester.getTopLeft(find.text('Antworten')).dy, greaterThan(rect.top));
    await tester.tap(find.text('Antworten'));
    await tester.pumpAndSettle();
    expect(find.text('Antworten'), findsNothing);
  });

  test('Einträge folgen SelectionActions', () {
    final event = message();
    void noop() {}
    final labels = messageMenuEntries(
      // Synchron: lookupL10n hängt nach testWidgets in dieser Datei.
      l10n: L10nDe(),
      event: event,
      actions: const SelectionActions(copy: true, info: true, delete: true),
      onReply: noop,
      onCopy: noop,
      onCopyMedia: noop,
      onForward: noop,
      onClaude: noop,
      onEdit: noop,
      onPin: noop,
      onSave: noop,
      onInfo: noop,
      onSelect: noop,
      onReport: noop,
      onDelete: noop,
      onSendAgain: noop,
    ).map((e) => e.label);
    expect(labels, ['Kopieren', 'An Claude', 'Info', 'Auswählen', 'Löschen']);
  });

  test('Bild: „Bild kopieren“, „Kopieren“ nur mit Beschriftung', () {
    final event = Event(
      type: EventTypes.Message,
      content: {'msgtype': MessageTypes.Image, 'body': 'a.png'},
      eventId: EventId('\$img'),
      senderId: UserId(other),
      originServerTs: DateTime(2026),
      room: room,
    );
    void noop() {}
    List<String> labels({required bool mediaOnly}) => [
      for (final e in messageMenuEntries(
        l10n: L10nDe(),
        event: event,
        actions: const SelectionActions(copy: true, copyMedia: true),
        onReply: noop,
        onCopy: noop,
        onCopyMedia: noop,
        mediaOnly: mediaOnly,
        onForward: noop,
        onClaude: noop,
        onEdit: noop,
        onPin: noop,
        onSave: noop,
        onInfo: noop,
        onSelect: noop,
        onReport: noop,
        onDelete: noop,
        onSendAgain: noop,
      ))
        e.label,
    ];
    expect(labels(mediaOnly: true), [
      'Bild kopieren',
      'An Claude',
      'Auswählen',
    ]);
    expect(labels(mediaOnly: false), [
      'Kopieren',
      'Bild kopieren',
      'An Claude',
      'Auswählen',
    ]);
  });
}
