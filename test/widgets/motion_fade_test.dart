import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _loading = Key('loading');
const _content = Key('content');

Widget _host(
  ValueListenable<bool> loaded, {
  bool reduced = false,
  bool crossFade = true,
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduced),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: ValueListenableBuilder<bool>(
        valueListenable: loaded,
        builder: (_, loaded, _) => MotionFade(
          crossFade: crossFade,
          child: loaded
              ? const SizedBox(key: _content, width: 100, height: 80)
              : const SizedBox(key: _loading, width: 20, height: 20),
        ),
      ),
    ),
  ),
);

double _opacity(WidgetTester tester, Key key) => tester
    .widget<FadeTransition>(
      find
          .ancestor(of: find.byKey(key), matching: find.byType(FadeTransition))
          .first,
    )
    .opacity
    .value;

double _height(WidgetTester tester) =>
    tester.getSize(find.byType(MotionFade)).height;

void main() {
  testWidgets('Laden blendet in den Inhalt über, die Höhe gleitet mit', (
    tester,
  ) async {
    final loaded = ValueNotifier(false);
    await tester.pumpWidget(_host(loaded));
    expect(_height(tester), 20);

    loaded.value = true;
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    // Mitten im Wechsel: beide da, der neue halb sichtbar, Höhe dazwischen.
    expect(find.byKey(_loading), findsOneWidget);
    expect(_opacity(tester, _content), inExclusiveRange(0.0, 1.0));
    expect(_height(tester), inExclusiveRange(20.0, 80.0));

    await tester.pump(Motion.medium);
    await tester.pump();
    expect(find.byKey(_loading), findsNothing);
    expect(_opacity(tester, _content), 1.0);
    expect(_height(tester), 80);
  });

  testWidgets('Ohne Überblenden geht der alte Inhalt sofort', (tester) async {
    final loaded = ValueNotifier(false);
    await tester.pumpWidget(_host(loaded, crossFade: false));

    loaded.value = true;
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    expect(find.byKey(_loading), findsNothing);
    expect(_opacity(tester, _content), inExclusiveRange(0.0, 1.0));
  });

  testWidgets('Springt bei „Bewegung reduzieren“', (tester) async {
    final loaded = ValueNotifier(false);
    await tester.pumpWidget(_host(loaded, reduced: true));

    loaded.value = true;
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_loading), findsNothing);
    expect(_opacity(tester, _content), 1.0);
    expect(_height(tester), 80);
  });
}
