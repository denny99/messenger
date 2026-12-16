// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member, implementation_imports

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/forwarded_label.dart';
import 'package:fluffychat/pages/chat/events/message_content.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/models/timeline_chunk.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  testWidgets('Weitergeleitet aus WhatsApp: Kopfzeile statt „↷ Forwarded“', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    await AppSettings.init(loadWebConfigFile: false);
    final client = await tester.runAsync(
      () async => Client(
        'forwarded_message_test',
        database: await MatrixSdkDatabase.init(
          'forwarded_message_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final room = Room(
      id: RoomId('!wa:x'),
      client: client!,
      membership: Membership.join,
    );
    final timeline = Timeline(
      room: room,
      chunk: TimelineChunk(events: []),
    );
    // So schickt mautrix-whatsapp eine weitergeleitete Textnachricht.
    final event = Event(
      content: {
        'msgtype': 'm.text',
        'body': '↷ Forwarded\n\nHallo du',
        'format': 'org.matrix.custom.html',
        'formatted_body':
            '<p data-mx-forwarded-notice><em>↷ Forwarded</em></p>Hallo du',
      },
      type: EventTypes.Message,
      eventId: EventId(r'$fwd'),
      senderId: UserId('@whatsapp_1:x'),
      originServerTs: DateTime(2026, 12, 16),
      room: room,
    );

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: MessageContent(
              event,
              timeline: timeline,
              textColor: Colors.black,
              linkColor: Colors.blue,
              borderRadius: BorderRadius.zero,
              selected: false,
              bigEmojis: const {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(ForwardedLabel), findsOneWidget);
    expect(find.text('Weitergeleitet'), findsOneWidget);
    final texts = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((t) => t.text.toPlainText())
        .join(' ');
    expect(texts, contains('Hallo du'));
    expect(texts, isNot(contains('Forwarded')));

    timeline.cancelSubscriptions();
  });
}
