import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _cover = Key('cover');
const _content = Key('content');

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
      builder: (_, shown, _) => build(shown),
    ),
  ),
);

Widget _coverOf(bool shown) => MotionCover(
  child: shown ? const ColoredBox(key: _cover, color: Color(0xFF000000)) : null,
);

double _opacityOf(WidgetTester tester, Key key) => tester
    .widget<FadeTransition>(
      find
          .ancestor(of: find.byKey(key), matching: find.byType(FadeTransition))
          .first,
    )
    .opacity
    .value;

void main() {
  testWidgets('Decke liegt sofort da und blendet beim Gehen aus', (
    tester,
  ) async {
    final shown = ValueNotifier(false);
    await tester.pumpWidget(_host(shown, _coverOf));
    expect(find.byKey(_cover), findsNothing);

    // Erscheinen: ohne Übergang, damit nichts durchscheint.
    shown.value = true;
    await tester.pump();
    expect(_opacityOf(tester, _cover), 1.0);
    expect(tester.getSize(find.byKey(_cover)), const Size(800, 600));

    // Gehen: in der halben Zeit halb ausgeblendet, danach weg.
    shown.value = false;
    await tester.pump();
    await tester.pump(Motion.exit ~/ 2);
    expect(_opacityOf(tester, _cover), inExclusiveRange(0.0, 1.0));
    await tester.pump(Motion.exit);
    await tester.pump();
    expect(find.byKey(_cover), findsNothing);
  });

  testWidgets('Decke geht bei „Bewegung reduzieren“ sofort', (tester) async {
    final shown = ValueNotifier(true);
    await tester.pumpWidget(_host(shown, _coverOf, reduced: true));
    expect(find.byKey(_cover), findsOneWidget);

    shown.value = false;
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_cover), findsNothing);
  });

  testWidgets('Überblenden: in der halben Zeit stehen beide da', (
    tester,
  ) async {
    final loaded = ValueNotifier(false);
    await tester.pumpWidget(
      _host(
        loaded,
        (loaded) => MotionCrossFade(
          child: loaded
              ? const SizedBox(key: _content, width: 50, height: 50)
              : const SizedBox(key: _cover, width: 20, height: 20),
        ),
      ),
    );
    loaded.value = true;
    await tester.pump();
    await tester.pump(Motion.medium ~/ 2);
    expect(find.byKey(_cover), findsOneWidget);
    expect(_opacityOf(tester, _content), inExclusiveRange(0.0, 1.0));
    await tester.pump(Motion.medium);
    await tester.pump();
    expect(find.byKey(_cover), findsNothing);
    expect(_opacityOf(tester, _content), 1.0);
  });

  testWidgets('Schütteln bei neuem Auslöser, still bei reduzierter Bewegung', (
    tester,
  ) async {
    for (final reduced in [false, true]) {
      final attempts = ValueNotifier(false);
      await tester.pumpWidget(
        _host(
          attempts,
          (failed) => Center(
            child: MotionShake(
              trigger: failed,
              child: const SizedBox(key: _content, width: 10, height: 10),
            ),
          ),
          reduced: reduced,
        ),
      );
      final start = tester.getTopLeft(find.byKey(_content));
      attempts.value = true;
      await tester.pump();
      await tester.pump(MotionShake.duration ~/ 12);
      final moved = tester.getTopLeft(find.byKey(_content)) != start;
      expect(moved, !reduced);
      await tester.pump(MotionShake.duration);
      expect(tester.getTopLeft(find.byKey(_content)), start);
    }
  });
}
