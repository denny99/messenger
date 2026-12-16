import 'dart:typed_data';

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

  testWidgets('Himmel über der Szene, gespiegelter Rand an den Seiten', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2000, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle, landscape: true);
    // Maßstab 1,4: Szene 1792×1120, je 104 frei an den Seiten, 180 darüber.
    await pumpScene(tester, bundle, size: const Size(2000, 1300));

    expect(
      tester.renderObject(scenePainter),
      paints
        // Himmel in der Farbe der obersten Zeile des Fixture-Hintergrunds.
        ..rect(
          rect: const Rect.fromLTRB(0, 0, 2000, 181),
          color: const Color(0xFF9FD3FF), // theme-ok: Testfarbe der Fixture
        )
        ..rect(rect: const Rect.fromLTRB(0, 180, 105, 1300))
        ..rect(rect: const Rect.fromLTRB(1895, 180, 2000, 1300)),
    );
    // Darüber der Hintergrund gespiegelt links und rechts, dann die Szene selbst und 4 Flocken (3 auf der
    // Szenenfläche, die größere Fläche bekommt aufgerundet eine mehr).
    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawImageRect, 2 + 1 + 4),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
  });

  testWidgets('Szene füllt die Breite: nichts zu füllen', (tester) async {
    final bundle = fixtureBundle();
    final warm = await preload(tester, bundle);
    await pumpScene(tester, bundle);

    expect(
      tester.renderObject(scenePainter),
      paintsExactlyCountTimes(#drawRect, 0),
    );

    await tester.pumpWidget(const SizedBox());
    warm.dispose();
  });

  group('sceneFillColorsOf', () {
    /// Bild [width] × [height], jede Zeile aus [rowOf] (Farbe je Spalte als RGB).
    Uint8List image(
      int width,
      int height,
      List<int> Function(int x, int y) at,
    ) {
      final bytes = Uint8List(width * height * 4);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final rgb = at(x, y);
          final i = (y * width + x) * 4;
          bytes.setAll(i, [...rgb, 255]);
        }
      }
      return bytes;
    }

    test('oben und unten das Mittel, dazwischen die häufigste Farbe', () {
      const sky = [20, 30, 60];
      const snow = [240, 245, 250];
      const tree = [30, 90, 40];
      // Obere Hälfte Himmel, untere Schnee; links ein Baum über beide.
      final bytes = image(
        100,
        64,
        (x, y) => x < 10 ? tree : (y < 32 ? sky : snow),
      );
      final fill = sceneFillColorsOf(bytes, 100, 64);
      int r(Color c) => (c.r * 255).round();
      int g(Color c) => (c.g * 255).round();
      // Mittel der obersten Zeile: 90 % Himmel, 10 % Baum.
      expect(r(fill.top), (0.9 * 20 + 0.1 * 30).floor());
      expect(g(fill.bottom), (0.9 * 245 + 0.1 * 90).floor());
      expect(fill.rows, hasLength(sceneFillRows));
      expect(fill.rows.first, fill.top);
      expect(fill.rows.last, fill.bottom);
      // Dazwischen kein Baumgrün, nur Himmel oder Schnee.
      for (final c in fill.rows.skip(1).take(sceneFillRows - 2)) {
        expect([sky[1], snow[1]], contains(g(c)));
      }
      expect(g(fill.rows[5]), sky[1]);
      expect(g(fill.rows[sceneFillRows - 5]), snow[1]);
    });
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

  group('Wechsel der Szene', () {
    /// Deckkraft der obersten (neuen) Szene.
    double newOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find.ancestor(
            of: scenePainter.last,
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;

    testWidgets('neue Szene blendet über die alte, danach nur noch eine', (
      tester,
    ) async {
      final bundle = fixtureBundle();
      await preload(tester, bundle);
      await preload(tester, bundle, dark: true);
      await pumpScene(tester, bundle);
      // Die erste Szene blendet ein.
      expect(newOpacity(tester), lessThan(1));
      await tester.pump(seasonSceneFade);
      await tester.pump();
      expect(scenePainter, findsOneWidget);
      expect(newOpacity(tester), 1);

      await pumpScene(tester, bundle, dark: true);
      await tester.pump(seasonSceneFade ~/ 2);
      // Mitten im Wechsel: alte und neue Szene, die neue halb da.
      expect(scenePainter, findsNWidgets(2));
      expect(newOpacity(tester), inExclusiveRange(0, 1));

      await tester.pump(seasonSceneFade);
      await tester.pump();
      expect(scenePainter, findsOneWidget);
      expect(newOpacity(tester), 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bei „Animationen reduzieren“ springt die Szene', (
      tester,
    ) async {
      final bundle = fixtureBundle();
      await preload(tester, bundle);
      await preload(tester, bundle, dark: true);
      await pumpScene(tester, bundle, disableAnimations: true);
      expect(newOpacity(tester), 1);

      await pumpScene(tester, bundle, disableAnimations: true, dark: true);
      await tester.pump();
      expect(scenePainter, findsOneWidget);
      expect(newOpacity(tester), 1);
    });
  });
}
