import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Bausteine für Zeilen (Chatliste): waagrechtes Aufklappen und weicher
/// Textstil.
void main() {
  Widget wrap(Widget child, {bool reduce = false}) => MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );

  testWidgets('MotionReveal waagrecht schiebt den Rest der Zeile weich', (
    tester,
  ) async {
    Widget row(bool shown) => wrap(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MotionReveal(
            axis: Axis.horizontal,
            alignment: Alignment.centerLeft,
            child: shown ? const SizedBox(width: 40, height: 10) : null,
          ),
          const SizedBox(key: ValueKey('rest'), width: 10, height: 10),
        ],
      ),
    );
    double restLeft() =>
        tester.getTopLeft(find.byKey(const ValueKey('rest'))).dx;

    await tester.pumpWidget(row(false));
    final start = restLeft();
    await tester.pumpWidget(row(true));
    await tester.pump(Motion.medium ~/ 2);
    // Halb aufgeklappt: die Zeile ist breiter geworden, aber noch nicht um
    // die ganzen 40 (sie bleibt mittig: der Rest rückt um die halbe Breite).
    final mid = (restLeft() - start) * 2;
    expect(mid, inExclusiveRange(0, 40));
    await tester.pump(Motion.medium);
    expect((restLeft() - start) * 2, moreOrLessEquals(40));

    await tester.pumpWidget(row(false), duration: Duration.zero);
    await tester.pumpWidget(wrap(const SizedBox()));
    // Mit „Bewegung reduzieren“ sofort.
    await tester.pumpWidget(
      wrap(
        reduce: true,
        const MotionReveal(
          axis: Axis.horizontal,
          child: SizedBox(key: ValueKey('box'), width: 40, height: 10),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('box'))).width, 40);
  });

  testWidgets('MotionTextStyle wechselt die Farbe weich und behält maxLines', (
    tester,
  ) async {
    Widget text(Color color, {bool reduce = false}) => wrap(
      reduce: reduce,
      DefaultTextStyle(
        style: const TextStyle(fontSize: 14),
        maxLines: 1,
        child: MotionTextStyle(
          style: TextStyle(color: color),
          child: const Text('12:00'),
        ),
      ),
    );
    TextStyle styleOfText() =>
        DefaultTextStyle.of(tester.element(find.text('12:00'))).style;
    int maxLinesOfText() =>
        DefaultTextStyle.of(tester.element(find.text('12:00'))).maxLines!;

    const from = Color(0xFF000000); // theme-ok: Testfarbe
    const to = Color(0xFFFF0000); // theme-ok: Testfarbe
    await tester.pumpWidget(text(from));
    expect(styleOfText().color, from);
    expect(styleOfText().fontSize, 14);
    expect(maxLinesOfText(), 1);

    await tester.pumpWidget(text(to));
    await tester.pump(Motion.fast ~/ 2);
    final mid = styleOfText().color!;
    expect(mid, isNot(from));
    expect(mid, isNot(to));
    await tester.pump(Motion.fast);
    expect(styleOfText().color, to);

    await tester.pumpWidget(text(from, reduce: true));
    await tester.pump();
    expect(styleOfText().color, from);
  });
}
