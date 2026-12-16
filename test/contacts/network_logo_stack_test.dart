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

  testWidgets('NetworkLogoStack: ein Netz mit neuem Chat wird weich voll, '
      'mit „Bewegung reduzieren“ sofort', (tester) async {
    Future<void> show({required bool faded, bool reduce = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduce),
                child: Scaffold(
                  body: Center(
                    child: NetworkLogoStack(
                      networks: [
                        ChatNetwork.signal,
                        if (!faded) ChatNetwork.whatsapp,
                      ],
                      faded: [if (faded) ChatNetwork.whatsapp],
                      ringColor: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    double opacityOf(ChatNetwork network) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.byWidgetPredicate(
                  (w) => w is NetworkLogo && w.network == network,
                ),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;

    await show(faded: true);
    expect(opacityOf(ChatNetwork.whatsapp), 0.45);
    await show(faded: false);
    await tester.pump(const Duration(milliseconds: 75));
    expect(opacityOf(ChatNetwork.whatsapp), inExclusiveRange(0.45, 1));
    expect(opacityOf(ChatNetwork.signal), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacityOf(ChatNetwork.whatsapp), 1);

    await show(faded: true, reduce: true);
    await tester.pump();
    expect(opacityOf(ChatNetwork.whatsapp), 0.45);
  });
}
