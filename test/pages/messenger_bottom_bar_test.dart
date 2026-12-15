import 'package:fluffychat/pages/chat_list/messenger_bottom_bar.dart';
import 'package:fluffychat/pages/chat_list/navigation_rail.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/widgets/fluffy_chat_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/test_client.dart';

/// Handy: untere Leiste statt Seitenleiste. Breiter Bildschirm
/// (Spaltenmodus): Seitenleiste wie bisher, keine untere Leiste.
void main() {
  late Client client;

  setUpAll(() async {
    client = await prepareTestClient(loggedIn: true);
    client.backgroundSync = false;
    // Den Personen-Index außerhalb der Fake-Zeit aufbauen: er holt beim
    // ersten Aufbau fehlende Vorschauen (echte Datenbank, 30-s-Zeitgeber),
    // die im Widget-Test sonst als offene Zeitgeber hängen bleiben.
    // Dasselbe für das eigene Profil (Kontoknopf im Suchfeld).
    PersonChats.of(client);
    await client.getProfileFromUserId(client.userID!);
    await Future<void>.delayed(const Duration(seconds: 2));
  });

  Future<void> pumpApp(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      FluffyChatApp(
        clients: [client],
        store: prefs,
        appLockSettings: (pincode: null, useBiometrics: false),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unpump(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('Handy: untere Leiste, keine Seitenleiste', (tester) async {
    await pumpApp(tester, const Size(400, 800));
    expect(find.byType(MessengerBottomBar), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(SpacesNavigationRail), findsNothing);
    await unpump(tester);
  });

  testWidgets('Spaltenmodus: Seitenleiste, keine untere Leiste', (
    tester,
  ) async {
    await pumpApp(tester, const Size(1400, 900));
    expect(find.byType(SpacesNavigationRail), findsOneWidget);
    expect(find.byType(MessengerBottomBar), findsNothing);
    await unpump(tester);
  });
}
