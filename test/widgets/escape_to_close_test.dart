import 'package:fluffychat/widgets/escape_to_close.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final navigatorKey = GlobalKey<NavigatorState>();

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) =>
            EscapeToClose(rootNavigatorKey: navigatorKey, child: child!),
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold(body: Text('Seite'));
          },
        ),
      ),
    );
    return context;
  }

  testWidgets('Esc schließt einen Dialog, auch einen ohne Tipp daneben', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(title: Text('Frage')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Frage'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Frage'), findsNothing);
    expect(find.text('Seite'), findsOneWidget);
  });

  testWidgets('Ladedialog bleibt, das Fenster darunter auch', (tester) async {
    final context = await pumpApp(tester);
    var panelClosed = false;
    void closePanel() => panelClosed = true;
    EscapeClosers.add(closePanel);
    addTearDown(() => EscapeClosers.remove(closePanel));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      routeSettings: const RouteSettings(name: noEscapeRouteName),
      builder: (_) => const AlertDialog(title: Text('Lädt')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Lädt'), findsOneWidget);
    expect(panelClosed, isFalse);
  });

  testWidgets('ohne Dialog schließt Esc das zuletzt geöffnete Fenster', (
    tester,
  ) async {
    await pumpApp(tester);
    final closed = <String>[];
    void first() => closed.add('erstes');
    void second() {
      closed.add('zweites');
      EscapeClosers.remove(second);
    }

    EscapeClosers.add(first);
    EscapeClosers.add(second);
    addTearDown(() => EscapeClosers.remove(first));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closed, ['zweites']);
    await tester.pump();
    expect(find.text('Seite'), findsOneWidget);
  });
}
