import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/empty_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {bool disableAnimations = false}) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: L10n.localizationsDelegates,
  supportedLocales: L10n.supportedLocales,
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Offset _logoAt(WidgetTester tester, String asset) =>
    tester.getTopLeft(find.image(AssetImage(asset)));

void main() {
  testWidgets('zeigt Text, Hinweis und das Gesicht der Laune', (tester) async {
    await tester.pumpWidget(
      _app(
        const EmptyState(
          kind: EmptyStateKind.offline,
          text: 'Keine Verbindung',
          detail: 'Omnigram macht ein Nickerchen',
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('Keine Verbindung'), findsOneWidget);
    expect(find.text('Omnigram macht ein Nickerchen'), findsOneWidget);
    expect(find.image(const AssetImage(EmptyState.faceAsleep)), findsOneWidget);
    expect(find.image(const AssetImage(EmptyState.letterZ)), findsNWidgets(3));
    expect(find.image(const AssetImage(EmptyState.magnifier)), findsNothing);

    await tester.pumpWidget(
      _app(const EmptyState(kind: EmptyStateKind.noResults, text: 'Nichts')),
    );
    await _settle(tester);
    expect(
      find.image(const AssetImage(EmptyState.faceCurious)),
      findsOneWidget,
    );
    expect(find.image(const AssetImage(EmptyState.magnifier)), findsOneWidget);
  });

  testWidgets('bewegt sich, solange Animationen erlaubt sind', (tester) async {
    await tester.pumpWidget(
      _app(const EmptyState(kind: EmptyStateKind.empty, text: 'Leer')),
    );
    await _settle(tester);
    final before = _logoAt(tester, EmptyState.faceAwake);
    await tester.pump(const Duration(milliseconds: 700));
    expect(_logoAt(tester, EmptyState.faceAwake), isNot(before));
    expect(tester.binding.hasScheduledFrame, isTrue);
    // Der wiederholende Controller hält den Test sonst offen.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('steht still mit „Animationen reduzieren“', (tester) async {
    await tester.pumpWidget(
      _app(
        const EmptyState(kind: EmptyStateKind.empty, text: 'Leer'),
        disableAnimations: true,
      ),
    );
    await _settle(tester);
    final before = _logoAt(tester, EmptyState.faceAwake);
    await tester.pump(const Duration(seconds: 2));
    expect(_logoAt(tester, EmptyState.faceAwake), before);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
