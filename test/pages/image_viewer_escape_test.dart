// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/image_viewer/image_viewer.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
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
  testWidgets('Bildansicht schließt mit Esc', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await SharedPreferences.getInstance();
    final client = await tester.runAsync(
      () async => Client(
        'image_viewer_escape_test',
        database: await MatrixSdkDatabase.init(
          'image_viewer_escape_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      ),
    );
    final room = Room(
      id: RoomId('!chat:x'),
      client: client!,
      membership: Membership.join,
    );
    final event = Event(
      content: {
        'msgtype': 'm.image',
        'body': 'bild.png',
        'url': 'mxc://x/bild',
      },
      type: EventTypes.Message,
      eventId: EventId(r'$bild'),
      senderId: UserId('@a:x'),
      originServerTs: DateTime(2026, 12, 16),
      room: room,
    );

    await tester.pumpWidget(
      Provider<MatrixState>.value(
        value: _FakeMatrix(client, store),
        child: MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => ImageViewer(event, outerContext: context),
                ),
                child: const Text('öffnen'),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('öffnen'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ImageViewer), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ImageViewer), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
