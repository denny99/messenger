import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('NetworkLogoStack zeigt höchstens drei Logos und +n', (
    tester,
  ) async {
    final networks = ChatNetwork.values.take(6).toList();
    await tester.pumpWidget(
      wrap(NetworkLogoStack(networks: networks, ringColor: Colors.black)),
    );
    expect(find.byType(NetworkLogo), findsNWidgets(3));
    expect(find.text('+3'), findsOneWidget);
  });

  testWidgets('NetworkLogoStack ohne Rest zeigt kein +n', (tester) async {
    final networks = ChatNetwork.values.take(2).toList();
    await tester.pumpWidget(
      wrap(NetworkLogoStack(networks: networks, ringColor: Colors.black)),
    );
    expect(find.byType(NetworkLogo), findsNWidgets(2));
    expect(find.textContaining('+'), findsNothing);
  });
}
