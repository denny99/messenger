import 'package:fluffychat/person_chat/delete_on_read_widgets.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(ValueListenable<bool> flame, {bool reduced = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduced),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: ValueListenableBuilder<bool>(
        valueListenable: flame,
        builder: (_, visible, _) => FlameBadge(
          visible: visible,
          child: const Icon(Icons.send_outlined),
        ),
      ),
    ),
  ),
);

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .descendant(
            of: find.byType(MotionPop),
            matching: find.byType(FadeTransition),
          )
          .last,
    )
    .opacity
    .value;

void main() {
  testWidgets('Flamme am Senden wächst hervor und geht wieder', (tester) async {
    final flame = ValueNotifier(false);
    await tester.pumpWidget(_host(flame));
    expect(find.byType(Badge), findsNothing);

    flame.value = true;
    await tester.pump();
    await tester.pump();
    await tester.pump(Motion.fast ~/ 2);
    expect(find.byType(Badge), findsOneWidget);
    expect(_opacity(tester), inExclusiveRange(0.0, 1.0));

    await tester.pump(Motion.fast);
    expect(_opacity(tester), 1.0);
    // An derselben Stelle wie ein Badge: oben rechts über dem Symbol.
    final icon = tester.getRect(find.byIcon(Icons.send_outlined));
    final badge = tester.getRect(find.byType(Badge));
    expect(badge.right, icon.right + 6);
    expect(badge.top, icon.top - 4);

    flame.value = false;
    await tester.pump();
    await tester.pump();
    await tester.pump(Motion.fast ~/ 2);
    expect(find.byType(Badge), findsOneWidget);
    await tester.pump(Motion.fast);
    await tester.pump(Motion.fast);
    expect(find.byType(Badge), findsNothing);
  });

  testWidgets('Bei „Bewegung reduzieren“ ist die Flamme sofort da', (
    tester,
  ) async {
    final flame = ValueNotifier(false);
    await tester.pumpWidget(_host(flame, reduced: true));
    flame.value = true;
    await tester.pump();
    await tester.pump();
    expect(_opacity(tester), 1.0);
  });
}
