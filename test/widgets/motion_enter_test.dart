import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _item = Key('item');

Widget _host(Widget child, {bool reduced = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: reduced),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: Column(mainAxisSize: MainAxisSize.min, children: [child]),
    ),
  ),
);

Widget _enter({required bool animate}) => MotionEnter(
  animate: animate,
  child: const SizedBox(key: _item, width: 100, height: 40),
);

double _height(WidgetTester tester) =>
    tester.getSize(find.byType(MotionEnter)).height;

void main() {
  testWidgets('Neues Element klappt mit Blenden auf und schneidet danach '
      'nicht mehr', (tester) async {
    await tester.pumpWidget(_host(_enter(animate: true)));
    expect(_height(tester), 0);

    await tester.pump(Motion.medium ~/ 2);
    expect(_height(tester), inExclusiveRange(0.0, 40.0));
    final fade = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.byKey(_item),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, inExclusiveRange(0.0, 1.0));
    expect(
      tester.widget<ClipRect>(find.byType(ClipRect)).clipBehavior,
      Clip.hardEdge,
    );

    await tester.pump(Motion.medium);
    expect(_height(tester), 40);
    expect(
      tester.widget<ClipRect>(find.byType(ClipRect)).clipBehavior,
      Clip.none,
    );
  });

  testWidgets('Ohne animate oder mit „Bewegung reduzieren“ sofort da', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_enter(animate: false)));
    expect(_height(tester), 40);
    expect(find.byType(ClipRect), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_host(_enter(animate: true), reduced: true));
    expect(_height(tester), 40);
  });

  testWidgets('Später gesetztes animate bewegt nichts mehr', (tester) async {
    await tester.pumpWidget(_host(_enter(animate: false)));
    await tester.pumpWidget(_host(_enter(animate: true)));
    expect(_height(tester), 40);
  });

  testWidgets('MotionSwitcher mit expand füllt den Platz, auch im Wechsel', (
    tester,
  ) async {
    Widget host(String key) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 200,
          height: 100,
          child: MotionSwitcher(
            expand: true,
            scale: 1,
            child: SizedBox.shrink(key: ValueKey(key)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(host('a'));
    await tester.pumpWidget(host('b'));
    await tester.pump(Motion.fast ~/ 2);
    expect(
      tester.getSize(find.byKey(const ValueKey('a'))),
      const Size(200, 100),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('b'))),
      const Size(200, 100),
    );
    expect(find.byType(ScaleTransition), findsNothing);
    await tester.pump(Motion.fast);
    await tester.pump();
    expect(find.byKey(const ValueKey('a')), findsNothing);
  });
}
