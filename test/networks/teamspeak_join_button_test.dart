// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/teamspeak_join_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'teamspeak_join_button_test',
      database: await MatrixSdkDatabase.init(
        'teamspeak_join_button_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room({
    String? url,
    String sender = '@teamspeakbot:x',
    int channelId = 7,
  }) {
    final r = Room(
      id: RoomId('!ts:x'),
      client: client,
      membership: Membership.join,
    );
    if (url != null) {
      r.setState(
        StrippedStateEvent(
          type: teamspeakChannelStateType,
          content: {'url': url, 'channel_id': channelId},
          senderId: UserId(sender),
          stateKey: '',
        ),
      );
    }
    return r;
  }

  const link = 'ts3server://klnmrvn.de?port=9987&channel=Gaming&cid=7';

  test('Link nur von der Bridge und nur ts3server://', () {
    expect(teamspeakJoinUri(room(url: link))?.host, 'klnmrvn.de');
    expect(teamspeakJoinUri(room()), isNull);
    expect(teamspeakJoinUri(room(url: link, sender: '@fremd:x')), isNull);
    expect(teamspeakJoinUri(room(url: 'https://example.org')), isNull);
    expect(teamspeakJoinUri(room(url: 'ts3server://?port=1')), isNull);
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(appBar: AppBar(actions: [child])),
      ),
    );
    // Die Übersetzungen laden asynchron.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('ohne Link nichts zu sehen', (tester) async {
    await pump(tester, TeamSpeakJoinButton(room: room()));
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('Tipp öffnet den Link', (tester) async {
    Uri? opened;
    await pump(
      tester,
      TeamSpeakJoinButton(
        room: room(url: link),
        launcher: (uri) async {
          opened = uri;
          return true;
        },
      ),
    );
    expect(find.byTooltip('Sprachkanal betreten'), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(opened.toString(), link);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Server-Chat: TeamSpeak öffnen; ohne Client ein Hinweis', (
    tester,
  ) async {
    await pump(
      tester,
      TeamSpeakJoinButton(
        room: room(url: 'ts3server://klnmrvn.de?port=9987', channelId: 0),
        launcher: (_) async => false,
      ),
    );
    expect(find.byTooltip('TeamSpeak öffnen'), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
