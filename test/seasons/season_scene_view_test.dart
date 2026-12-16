import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'disk_asset_bundle.dart';

/// Die Szene aus test/seasons/fixture/: Hintergrund, Haus (glow), Weihnachtsmann (cross, 2 Einzelbilder), Rakete
/// (burst), Mond (nur dunkel), 3 Schneeflocken.
void main() {
  final scenePainter = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is SeasonScenePainter,
  );

  /// Lädt die Szene einmal mit echter Ein- und Ausgabe vor; das Widget findet die Bilder dann im Cache.
  Future<SeasonSceneImages> preload(
    WidgetTester tester,
    DiskAssetBundle bundle, {
    bool dark = false,
    bool landscape = false,
  }) async => (await tester.runAsync(
    () => loadSeasonScene(
      bundle,
      Season.christmas,
      dark: dark,
      landscape: landscape,
    ),
  ))!;

  Future<void> pumpScene(
    WidgetTester tester,
    DiskAssetBundle bundle, {
    bool disableAnimations = false,
    bool dark = false,
    Season season = Season.christmas,
    Size size = const Size(390, 844),
  }) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: DefaultAssetBundle(
          bundle: bundle,
          child: Center(
            child: SizedBox.fromSize(
              size: size,
              child: SeasonSceneView(season: season, dark: dark),
            ),
          ),
        ),
      ),
    );
    // Die vorgeladenen Futures gehören zur echten Zone: kurz echt warten, dann das geladene Bild zeichnen.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }

  testWidgets('zeichnet Hintergrund, Ebenen und Teilchen', (tester) async {
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle);
    await pumpScene(tester, bundle);

    expect(scenePainter, findsOneWidget);
    // t = 0: Hintergrund, Haus, Weihnachtsmann (cross ab 0), 3 Flocken; die Rakete wartet noch.
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 6),
    );

    // t = 1,5: Rakete steigt als Funke (zwei Kreise), noch ohne Bild.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawCircle, 2),
    );
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 6),
    );

    // t = 2,5: Feuerwerk blüht, ein Bild mehr.
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 7),
    );

    // t = 30: Weihnachtsmann ist durch (aktiv 0–24 s), die Rakete wieder unsichtbar.
    await tester.pump(const Duration(milliseconds: 27500));
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 5),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
    expect(debugSeasonImageCount(bundle), 0);
  });

  testWidgets('bei „Animationen reduzieren“ keine cross-Ebene', (tester) async {
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle);
    await pumpScene(tester, bundle, disableAnimations: true);

    // Hintergrund, Haus, 3 Flocken; kein Weihnachtsmann, keine Rakete, kein Funke.
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 5),
    );
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 5),
    );
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawCircle, 0),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
  });

  testWidgets('dunkel: Ebenen nur für dunkel kommen dazu', (tester) async {
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle, dark: true);
    await pumpScene(tester, bundle, dark: true);

    // Wie hell plus Mond.
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 7),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
  });

  testWidgets('breite Fläche nimmt das Querformat', (tester) async {
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle, landscape: true);
    await pumpScene(tester, bundle, size: const Size(800, 500));

    // Querformat der Fixture: nur Hintergrund und Flocken.
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 4),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
  });

  testWidgets('fehlende Szene: nichts gezeichnet, kein Absturz', (
    tester,
  ) async {
    final bundle = fixtureBundle();
    await pumpScene(tester, bundle, season: Season.summer);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(scenePainter, findsNothing);
    expect(bundle.loads.keys, contains('assets/seasons/summer/scene.json'));
  });
}
