// Messenger: Ein Popup im Chat (etwa das Menü am Avatar) liegt auf dem
// Navigator der rechten Spalte. Wählt man links einen anderen Chat, muss es
// zugehen, auch wenn beide Chats dasselbe Routen-Muster haben.

import 'package:fluffychat/config/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Popup schließt beim Wechsel des Chats in der Liste', (
    tester,
  ) async {
    // Breit genug für die zwei Spalten (Mac-Fenster).
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/rooms/person/marvin',
      routes: [
        // Wie in AppRoutes: die Liste links außerhalb des inneren
        // Navigators, der Chat rechts darin.
        ShellRoute(
          builder: (context, state, child) => Row(
            children: [
              SizedBox(
                width: 300,
                child: Column(
                  children: [
                    TextButton(
                      onPressed: () => context.go('/rooms/person/marvin'),
                      child: const Text('Marvin'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/rooms/person/yannick'),
                      child: const Text('Yannick'),
                    ),
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
          routes: [
            GoRoute(
              path: '/rooms',
              pageBuilder: (context, state) => AppRoutes.defaultPageBuilder(
                context,
                state,
                const SizedBox.shrink(),
              ),
              routes: [
                GoRoute(
                  path: 'person/:personKey',
                  pageBuilder: (context, state) => AppRoutes.defaultPageBuilder(
                    context,
                    state,
                    _ChatStub(
                      key: ValueKey(state.uri),
                      name: state.pathParameters['personKey']!,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Chat mit marvin'), findsOneWidget);

    await tester.tap(find.text('Avatar'));
    await tester.pumpAndSettle();
    expect(find.text('Benutzer melden'), findsOneWidget);

    // Die Schranke des Menüs deckt nur die rechte Spalte: der Tipp links
    // kommt bei der Liste an.
    await tester.tap(find.text('Yannick'));
    await tester.pumpAndSettle();

    expect(find.text('Chat mit yannick'), findsOneWidget);
    expect(find.text('Benutzer melden'), findsNothing);
    expect(_ChatStubState.menuResults, [null]);
  });
}

class _ChatStub extends StatefulWidget {
  const _ChatStub({super.key, required this.name});

  final String name;

  @override
  State<_ChatStub> createState() => _ChatStubState();
}

class _ChatStubState extends State<_ChatStub> {
  /// Was die Menüs zurückgegeben haben (null: ohne Auswahl geschlossen).
  static final menuResults = <String?>[];

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('Chat mit ${widget.name}'),
      Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            // Wie showMemberActionsPopupMenu: showMenu auf dem nächsten
            // Navigator, hier dem der rechten Spalte.
            final result = await showMenu<String>(
              context: context,
              position: const RelativeRect.fromLTRB(400, 100, 400, 100),
              items: const [
                PopupMenuItem(value: 'mention', child: Text('Erwähnen')),
                PopupMenuItem(value: 'report', child: Text('Benutzer melden')),
              ],
            );
            menuResults.add(result);
          },
          child: const Text('Avatar'),
        ),
      ),
    ],
  );
}
