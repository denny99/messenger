import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _panel = Key('panel');

Widget _host(
  ValueListenable<bool> shown,
  Widget Function(bool) build, {
  bool reduced = false,
}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduced),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (_, shown, _) =>
          Align(alignment: Alignment.bottomLeft, child: build(shown)),
    ),
  ),
);

Widget _panelSwitcher(bool shown) => MotionPanelSwitcher(
  child: shown ? const SizedBox(key: _panel, width: 100, height: 100) : null,
);

Widget _reveal(bool shown) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    MotionReveal(
      child: shown ? const SizedBox(key: _panel, width: 100, height: 40) : null,
    ),
  ],
);

double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find
          .ancestor(
            of: find.byKey(_panel),
            matching: find.byType(FadeTransition),
          )
          .first,
    )
    .opacity
    .value;

void main() {
  testWidgets('Fenster blendet ein und aus, in der halben Zeit halb', (
    tester,
  ) async {
    final shown = ValueNotifier(false);
    await tester.pumpWidget(_host(shown, _panelSwitcher));
    expect(find.byKey(_panel), findsNothing);

    shown.value = true;
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    expect(_opacity(tester), inExclusiveRange(0.0, 1.0));
    // Kommt noch von unten herauf.
    final rising = tester.getRect(find.byKey(_panel));
    await tester.pump(Motion.medium);
    expect(_opacity(tester), 1.0);
    expect(tester.getRect(find.byKey(_panel)).top, lessThan(rising.top));

    shown.value = false;
    await tester.pump();
    await tester.pump(Motion.exit ~/ 2);
    expect(find.byKey(_panel), findsOneWidget);
    expect(_opacity(tester), inExclusiveRange(0.0, 1.0));
    await tester.pump(Motion.exit);
    expect(find.byKey(_panel), findsNothing);
  });

  testWidgets('Fenster springt bei „Bewegung reduzieren“', (tester) async {
    final shown = ValueNotifier(false);
    await tester.pumpWidget(_host(shown, _panelSwitcher, reduced: true));

    shown.value = true;
    await tester.pump();
    expect(_opacity(tester), 1.0);

    shown.value = false;
    await tester.pump();
    expect(find.byKey(_panel), findsNothing);
  });

  testWidgets('Leiste klappt auf und zu', (tester) async {
    final shown = ValueNotifier(false);
    await tester.pumpWidget(_host(shown, _reveal));
    expect(find.byKey(_panel), findsNothing);

    shown.value = true;
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    final half = tester.getSize(find.byType(MotionReveal)).height;
    expect(half, inExclusiveRange(0.0, 40.0));
    await tester.pump(Motion.medium);
    expect(tester.getSize(find.byType(MotionReveal)).height, 40.0);

    shown.value = false;
    await tester.pump();
    await tester.pump(Motion.exit ~/ 2);
    expect(
      tester.getSize(find.byType(MotionReveal)).height,
      inExclusiveRange(0.0, 40.0),
    );
    await tester.pump(Motion.exit);
    expect(find.byKey(_panel), findsNothing);
    expect(tester.getSize(find.byType(MotionReveal)).height, 0.0);
  });

  testWidgets('Leiste springt bei „Bewegung reduzieren“', (tester) async {
    final shown = ValueNotifier(false);
    await tester.pumpWidget(_host(shown, _reveal, reduced: true));

    shown.value = true;
    await tester.pump();
    expect(tester.getSize(find.byType(MotionReveal)).height, 40.0);
  });

  testWidgets('Kachel wird beim Drücken kleiner und danach wieder groß', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: PressScale(
            // Eine Fläche, die Tipps annimmt, wie die InkWell einer Kachel.
            child: ColoredBox(
              color: Color(0x00000000), // theme-ok: unsichtbare Testfläche
              child: SizedBox(key: _panel, width: 60, height: 60),
            ),
          ),
        ),
      ),
    );
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_panel)),
    );
    await tester.pump();
    expect(scale(), 0.95);
    await gesture.up();
    await tester.pump();
    expect(scale(), 1.0);
  });
}
