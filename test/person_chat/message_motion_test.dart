// ignore_for_file: depend_on_referenced_packages, implementation_imports

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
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
  late Room room;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.init(loadWebConfigFile: false);
    client = Client(
      'message_motion_test',
      database: await MatrixSdkDatabase.init(
        'message_motion_test',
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

  Event message(EventStatus status) => Event(
    type: EventTypes.Message,
    content: {'msgtype': MessageTypes.Text, 'body': 'Hallo Welt'},
    eventId: EventId('\$m1'),
    senderId: UserId('@other:x'),
    originServerTs: DateTime(2026, 12, 15, 10, 30),
    room: room,
    status: status,
  );

  Future<void> pump(
    WidgetTester tester,
    ValueListenable<Event> event, {
    bool animateIn = false,
  }) async {
    final scroll = ScrollController();
    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: ListView(
              controller: scroll,
              children: [
                ValueListenableBuilder<Event>(
                  valueListenable: event,
                  builder: (_, event, _) => Message(
                    event,
                    timeline: Timeline(
                      room: room,
                      chunk: TimelineChunk(events: [event]),
                    ),
                    animateIn: animateIn,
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
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Das Absenderbild fragt den (nicht vorhandenen) Server; dessen
  /// Zeitüberschreitung abwarten.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 11));
  }

  double revealOf(WidgetTester tester, Finder text) => tester
      .widget<SizeTransition>(
        find.ancestor(of: text, matching: find.byType(SizeTransition)).first,
      )
      .sizeFactor
      .value;

  testWidgets('„Wird gesendet“ klappt zu, die Uhrzeit klappt auf', (
    tester,
  ) async {
    final event = ValueNotifier(message(EventStatus.sending));
    await pump(tester, event);
    await settle(tester);
    final sending = find.textContaining('Wird gesendet');
    final time = find.textContaining('10:30');
    expect(sending, findsOneWidget);
    expect(time, findsNothing);

    event.value = message(EventStatus.synced);
    await tester.pump();
    await tester.pump(Motion.exit ~/ 2);
    expect(revealOf(tester, sending), inExclusiveRange(0.0, 1.0));
    expect(revealOf(tester, time), inExclusiveRange(0.0, 1.0));

    await settle(tester);
    expect(sending, findsNothing);
    expect(revealOf(tester, time), 1.0);
  });

  testWidgets('die neueste Nachricht wächst herein', (tester) async {
    final event = ValueNotifier(message(EventStatus.synced));
    await pump(tester, event);
    await settle(tester);
    final full = tester.getSize(find.byType(Message)).height;

    // Neue Zeile: erst ein anderer Baum, damit sie neu entsteht.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, event, animateIn: true);
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    final half = tester.getSize(find.byType(Message)).height;
    expect(half, greaterThan(0));
    expect(half, lessThan(full));

    await settle(tester);
    expect(tester.getSize(find.byType(Message)).height, full);
  });
}
