import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:fluffychat/seasons/season_scene.dart';
import 'package:flutter_test/flutter_test.dart';

SceneLayer layer(List<Motion> motion, {Rect? rect}) => SceneLayer(
  id: 'x',
  frames: const ModePair(['a.png'], ['b.png']),
  rect: rect ?? const Rect.fromLTWH(10, 20, 100, 50),
  motion: motion,
);

void main() {
  group('SeasonScene.parse', () {
    final scene = SeasonScene.parse(
      File('test/seasons/fixture/scene.json').readAsStringSync(),
    );

    test('liest Saison, Teilchen und beide Ausrichtungen', () {
      expect(scene.season, 'christmas');
      final particles = scene.particles!;
      expect(particles.kind, ParticleKind.snow);
      expect(particles.count, 3);
      expect(particles.sprites.of(dark: true), ['flake.png']);
      expect(particles.minSize, 6);
      expect(particles.maxSize, 12);
      expect(particles.minFallSeconds, 14);
      expect(particles.maxFallSeconds, 24);
      expect(particles.spins, isFalse);

      final portrait = scene.orientation(landscape: false)!;
      expect(portrait.size, const Size(390, 844));
      expect(portrait.background.of(dark: false), 'bg.png');
      expect(portrait.layers.map((l) => l.id), [
        'house',
        'santa',
        'rocket',
        'moon',
      ]);
      final landscape = scene.orientation(landscape: true)!;
      expect(landscape.size, const Size(1280, 800));
      expect(landscape.layers, isEmpty);
    });

    test('Ebenen: Einzelbilder, Rechteck, Anker, Modi, Bewegungen', () {
      final layers = scene.orientation(landscape: false)!.layers;
      final santa = layers[1];
      expect(santa.frames.of(dark: false), ['santa_0.png', 'santa_1.png']);
      expect(santa.frameSeconds, 0.4);
      expect(santa.rect, const Rect.fromLTWH(-160, 150, 150, 60));
      expect(santa.anchor, const Offset(0.5, 0.5));
      expect(santa.motion, [isA<CrossMotion>(), isA<BobMotion>()]);
      final cross = santa.motion.first as CrossMotion;
      expect(cross.period, 60);
      expect(cross.active, 24);
      expect(cross.from, const Offset(-160, 150));
      expect(cross.to, const Offset(400, 120));
      expect(santa.onlyWhenMoving, isTrue);

      final house = layers.first;
      // „wobble“ ist unbekannt und fällt weg.
      expect(house.motion, [isA<GlowMotion>()]);
      expect(house.inLight && house.inDark, isTrue);
      expect(house.onlyWhenMoving, isFalse);

      final moon = layers.last;
      expect(moon.showsIn(dark: true), isTrue);
      expect(moon.showsIn(dark: false), isFalse);
      expect(moon.frames.of(dark: false), isEmpty);
    });

    test('fehlende Ausrichtung nimmt die andere', () {
      final only = SeasonScene.parse(
        '{"season": "x", "orientations": {"portrait": '
        '{"size": [390, 844], "background": {}, "layers": []}}}',
      );
      expect(only.orientation(landscape: true), same(only.portrait));
      expect(only.particles, isNull);
      expect(only.portrait!.background.of(dark: true), isNull);
    });

    test('kaputte Datei wirft', () {
      expect(() => SeasonScene.parse('[]'), throwsFormatException);
      expect(() => SeasonScene.parse('{'), throwsFormatException);
      expect(
        () => SeasonScene.parse(
          '{"orientations": {"portrait": {"size": [390], "layers": []}}}',
        ),
        throwsFormatException,
      );
    });
  });

  group('stateAt', () {
    test('ohne Bewegung: Ruhelage', () {
      final s = stateAt(layer(const []), 12.3);
      expect(s.offset, Offset.zero);
      expect(s.rotation, 0);
      expect(s.scale, 1);
      expect(s.opacity, 1);
      expect(s.spark, isNull);
    });

    test('cross: sichtbar nur in [delay, delay + active) jeder Periode', () {
      final l = layer(const [
        CrossMotion(
          period: 60,
          active: 24,
          delay: 10,
          from: Offset(-160, 150),
          to: Offset(400, 120),
        ),
      ]);
      expect(stateAt(l, 9.99).visible, isFalse);
      final start = stateAt(l, 10);
      expect(start.visible, isTrue);
      expect(start.rectOf(l).topLeft, const Offset(-160, 150));
      final middle = stateAt(l, 22);
      expect(middle.rectOf(l).topLeft, const Offset(120, 135));
      expect(stateAt(l, 33.99).visible, isTrue);
      expect(stateAt(l, 34).visible, isFalse);
      expect(stateAt(l, 59).visible, isFalse);
      // Nächste Periode.
      expect(stateAt(l, 70).rectOf(l).topLeft, const Offset(-160, 150));
      expect(stateAt(l, 94).visible, isFalse);
    });

    test('cross: Fenster über das Periodenende hinaus', () {
      final l = layer(const [
        CrossMotion(
          period: 10,
          active: 4,
          delay: 8,
          from: Offset.zero,
          to: Offset(40, 0),
        ),
      ]);
      expect(stateAt(l, 9).rectOf(l).topLeft, const Offset(10, 0));
      expect(stateAt(l, 11).rectOf(l).topLeft, const Offset(30, 0));
      expect(stateAt(l, 12).visible, isFalse);
    });

    test('bob: senkrechter Sinus, phase in Sekunden', () {
      final l = layer(const [BobMotion(amp: 3, seconds: 2)]);
      expect(stateAt(l, 0).offset.dy, closeTo(0, 1e-9));
      expect(stateAt(l, 0.5).offset.dy, closeTo(3, 1e-9));
      expect(stateAt(l, 1.5).offset.dy, closeTo(-3, 1e-9));
      final shifted = layer(const [BobMotion(amp: 3, seconds: 2, phase: 0.5)]);
      expect(stateAt(shifted, 0).offset.dy, closeTo(3, 1e-9));
    });

    test('hop: einmal je Zyklus nach oben', () {
      final l = layer(const [HopMotion(height: 10, seconds: 1)]);
      expect(stateAt(l, 0).offset.dy, closeTo(0, 1e-9));
      expect(stateAt(l, 0.5).offset.dy, closeTo(-10, 1e-9));
      expect(stateAt(l, 0.25).offset.dy, closeTo(-10 * math.sqrt1_2, 1e-9));
      expect(stateAt(l, 1).offset.dy, closeTo(0, 1e-9));
    });

    test('sway: Drehung in Grad als Sinus', () {
      final l = layer(const [SwayMotion(deg: 10, seconds: 4)]);
      expect(stateAt(l, 0).rotation, closeTo(0, 1e-9));
      expect(stateAt(l, 1).rotation, closeTo(10 * math.pi / 180, 1e-9));
      expect(stateAt(l, 3).rotation, closeTo(-10 * math.pi / 180, 1e-9));
    });

    test('drift: waagerecht hin und her', () {
      final l = layer(const [DriftMotion(dx: 20, seconds: 8)]);
      expect(stateAt(l, 2).offset, const Offset(20, 0));
      expect(stateAt(l, 6).offset.dx, closeTo(-20, 1e-9));
    });

    test('glow: weich zwischen min und max', () {
      final l = layer(const [GlowMotion(min: 0.4, max: 1, seconds: 2)]);
      expect(stateAt(l, 0).opacity, closeTo(0.4, 1e-9));
      expect(stateAt(l, 0.5).opacity, closeTo(0.7, 1e-9));
      expect(stateAt(l, 1).opacity, closeTo(1, 1e-9));
    });

    test('blink: an im Anteil on, sonst aus', () {
      final l = layer(const [BlinkMotion(seconds: 2, on: 0.25)]);
      expect(stateAt(l, 0).opacity, 1);
      expect(stateAt(l, 0.49).opacity, 1);
      expect(stateAt(l, 0.5).opacity, 0);
      expect(stateAt(l, 1.9).opacity, 0);
      expect(stateAt(l, 2).opacity, 1);
    });

    test('rise: linear versetzt, Deckkraft 1 → 0', () {
      final l = layer(const [RiseMotion(dy: -40, seconds: 4)]);
      expect(stateAt(l, 0).offset.dy, closeTo(0, 1e-9));
      expect(stateAt(l, 0).opacity, 1);
      final half = stateAt(l, 2);
      expect(half.offset.dy, closeTo(-20, 1e-9));
      expect(half.opacity, closeTo(0.5, 1e-9));
    });

    test('Wirkungen addieren sich, Deckkraft multipliziert sich', () {
      final l = layer(const [
        BobMotion(amp: 3, seconds: 2),
        DriftMotion(dx: 5, seconds: 2),
        GlowMotion(min: 0.5, max: 0.5, seconds: 1),
        RiseMotion(dy: -10, seconds: 2),
      ]);
      final s = stateAt(l, 0.5);
      expect(s.offset.dx, closeTo(5, 1e-9));
      expect(s.offset.dy, closeTo(3 - 2.5, 1e-9));
      expect(s.opacity, closeTo(0.5 * 0.75, 1e-9));
    });

    group('burst', () {
      const rect = Rect.fromLTWH(200, 100, 80, 80);
      final l = layer(const [
        BurstMotion(
          period: 6,
          delay: 1,
          rocket: 1,
          bloom: 2,
          from: Offset(240, 844),
        ),
      ], rect: rect);

      test('vor dem Start unsichtbar, ohne Funken', () {
        final s = stateAt(l, 0.5);
        expect(s.visible, isFalse);
        expect(s.spark, isNull);
      });

      test('Rakete: Funke steigt zur Mitte, Ebene unsichtbar', () {
        final start = stateAt(l, 1);
        expect(start.visible, isFalse);
        expect(start.spark, const Offset(240, 844));
        final half = stateAt(l, 1.5);
        expect(
          half.spark,
          Offset.lerp(const Offset(240, 844), rect.center, .5),
        );
      });

      test('Blüte: Maßstab 0,2 → 1, Deckkraft 1 → 0', () {
        final open = stateAt(l, 2);
        expect(open.spark, isNull);
        expect(open.scale, closeTo(0.2, 1e-9));
        expect(open.opacity, closeTo(1, 1e-9));
        final half = stateAt(l, 3);
        expect(half.scale, closeTo(0.6, 1e-9));
        expect(half.opacity, closeTo(0.5, 1e-9));
      });

      test('danach unsichtbar bis zur nächsten Periode', () {
        expect(stateAt(l, 4).visible, isFalse);
        expect(stateAt(l, 6.9).spark, isNull);
        expect(stateAt(l, 7.5).spark, isNotNull);
      });
    });

    test('Einzelbilder wechseln alle frameSeconds, je Modus gezählt', () {
      const l = SceneLayer(
        id: 'santa',
        frames: ModePair(['a', 'b'], ['c', 'd', 'e']),
        frameSeconds: 0.4,
        rect: Rect.fromLTWH(0, 0, 10, 10),
      );
      expect(stateAt(l, 0).frame, 0);
      expect(stateAt(l, 0.39).frame, 0);
      expect(stateAt(l, 0.4).frame, 1);
      expect(stateAt(l, 0.8).frame, 0);
      expect(stateAt(l, 0.8, dark: true).frame, 2);
      expect(stateAt(l, 1.2, dark: true).frame, 0);
    });

    test('still: Ruhelage, cross und burst ausgeblendet', () {
      final moving = layer(const [
        BobMotion(amp: 3, seconds: 2),
        SwayMotion(deg: 10, seconds: 2),
        GlowMotion(min: 0.2, max: 0.8, seconds: 2),
      ]);
      final s = stateAt(moving, 0.5, still: true);
      expect(s.offset, Offset.zero);
      expect(s.rotation, 0);
      expect(s.opacity, closeTo(0.8, 1e-9));
      final santa = layer(const [
        CrossMotion(
          period: 60,
          active: 24,
          delay: 0,
          from: Offset.zero,
          to: Offset(100, 0),
        ),
      ]);
      expect(stateAt(santa, 5, still: true).visible, isFalse);
      final rocket = layer(const [
        BurstMotion(
          period: 6,
          delay: 0,
          rocket: 1,
          bloom: 2,
          from: Offset.zero,
        ),
      ]);
      final r = stateAt(rocket, 0.5, still: true);
      expect(r.visible, isFalse);
      expect(r.spark, isNull);
    });
  });

  group('Teilchen', () {
    const particles = SceneParticles(
      kind: ParticleKind.leaves,
      count: 20,
      sprites: ModePair(['l.png'], ['d.png']),
      minSize: 6,
      maxSize: 12,
      minFallSeconds: 14,
      maxFallSeconds: 24,
    );
    const size = Size(390, 844);

    test('fester Seed: gleich verteilt, Werte in den Bereichen', () {
      final a = seedParticles(particles, size);
      final b = seedParticles(particles, size);
      expect(a, hasLength(20));
      for (var i = 0; i < a.length; i++) {
        expect(a[i].x, b[i].x);
        expect(a[i].start, b[i].start);
        expect(a[i].size, inInclusiveRange(6, 12));
        expect(a[i].fallSeconds, inInclusiveRange(14, 24));
        expect(a[i].x, inInclusiveRange(0, 390));
        expect(a[i].spin, isNot(0));
      }
    });

    test('fallen von oben nach unten und beginnen wieder oben', () {
      final p = seedParticles(particles, size).first;
      final travel = size.height + 2 * p.size;
      final y0 = particleAt(p, size, 0).center.dy;
      final y1 = particleAt(p, size, 1).center.dy;
      expect(
        (y1 - y0 + travel) % travel,
        closeTo(travel / p.fallSeconds, 1e-6),
      );
      expect(particleAt(p, size, p.fallSeconds).center.dy, closeTo(y0, 1e-6));
    });

    test('Schnee dreht sich nicht, Blätter schon', () {
      const snow = SceneParticles(
        kind: ParticleKind.snow,
        count: 5,
        sprites: ModePair(['s.png'], ['s.png']),
        minSize: 6,
        maxSize: 12,
        minFallSeconds: 14,
        maxFallSeconds: 24,
      );
      for (final p in seedParticles(snow, size)) {
        expect(p.spin, 0);
      }
      final leaf = seedParticles(particles, size).first;
      expect(
        particleAt(leaf, size, 1).rotation,
        isNot(particleAt(leaf, size, 0).rotation),
      );
    });

    test('kind none: keine Teilchen', () {
      const none = SceneParticles(
        kind: ParticleKind.none,
        count: 5,
        sprites: ModePair([], []),
        minSize: 1,
        maxSize: 2,
        minFallSeconds: 1,
        maxFallSeconds: 2,
      );
      expect(seedParticles(none, size), isEmpty);
    });
  });

  group('Ausrichtung und fitScene', () {
    const portrait = Size(390, 844);
    const landscape = Size(1280, 800);

    /// Ausrichtung nach [sceneLandscapeFor] und die Abbildung der passenden Szene.
    ({bool landscape, double scale, Offset offset, Rect visible}) fit(
      Size box,
    ) {
      final wide = sceneLandscapeFor(box);
      final f = fitScene(wide ? landscape : portrait, box);
      return (
        landscape: wide,
        scale: f.scale,
        offset: f.offset,
        visible: f.visible,
      );
    }

    void expectOffset(Offset actual, double dx, double dy) {
      expect(actual.dx, closeTo(dx, 1e-9), reason: 'dx');
      expect(actual.dy, closeTo(dy, 1e-9), reason: 'dy');
    }

    test('nach Breite, nicht nach Seitenverhältnis', () {
      expect(sceneLandscapeFor(const Size(390, 844)), isFalse);
      expect(sceneLandscapeFor(const Size(599, 300)), isFalse);
      expect(sceneLandscapeFor(const Size(600, 2000)), isTrue);
      expect(sceneLandscapeFor(const Size(844, 390)), isTrue);
    });

    test('Handy hochkant 390×844: Hochformat 1:1', () {
      final f = fit(const Size(390, 844));
      expect(f.landscape, isFalse);
      expect(f.scale, 1);
      expectOffset(f.offset, 0, 0);
      expect(f.visible, const Rect.fromLTWH(0, 0, 390, 844));
    });

    test('Handy quer 844×390: Querformat an der Breite, oben beschnitten', () {
      final f = fit(const Size(844, 390));
      expect(f.landscape, isTrue);
      expect(f.scale, closeTo(844 / 1280, 1e-9));
      expectOffset(f.offset, 0, 390 - 800 * 844 / 1280);
      expect(f.offset.dy, closeTo(-137.5, 1e-9));
      expect(f.visible.bottom, closeTo(800, 1e-9));
    });

    test('Mac-Chat 1000×1450: Querformat, Himmel darüber', () {
      final f = fit(const Size(1000, 1450));
      expect(f.landscape, isTrue);
      expect(f.scale, closeTo(0.78125, 1e-9));
      expectOffset(f.offset, 0, 1450 - 625);
      // Über der Szene 1056 Einheiten Himmel, unten bündig.
      expect(f.visible.top, closeTo(-1056, 1e-9));
      expect(f.visible.bottom, closeTo(800, 1e-9));
      expect(f.visible.width, closeTo(1280, 1e-9));
    });

    test('breiter Bildschirm 2000×1200: höchstens 1,4, mittig', () {
      final f = fit(const Size(2000, 1200));
      expect(f.landscape, isTrue);
      expect(f.scale, sceneMaxScale);
      expectOffset(f.offset, (2000 - 1280 * 1.4) / 2, 1200 - 800 * 1.4);
      expect(f.offset.dx, closeTo(104, 1e-9));
      expect(f.offset.dy, closeTo(80, 1e-9));
      expect(f.visible.left, closeTo(-104 / 1.4, 1e-9));
    });

    test('iPad hochkant 820×1180: Querformat, Himmel darüber', () {
      final f = fit(const Size(820, 1180));
      expect(f.landscape, isTrue);
      expect(f.scale, closeTo(820 / 1280, 1e-9));
      expectOffset(f.offset, 0, 1180 - 800 * 820 / 1280);
      expect(f.offset.dy, closeTo(667.5, 1e-9));
    });

    test('Grenzen: nie kleiner als 0,6, seitlich beschnitten', () {
      final narrow = fit(const Size(600, 400));
      expect(narrow.landscape, isTrue);
      expect(narrow.scale, sceneMinScale);
      expectOffset(narrow.offset, (600 - 768) / 2, 400 - 480);
      // Hochformat knapp unter der Grenze: 1,4 statt 560/390, schmale Ränder.
      final wide = fit(const Size(560, 900));
      expect(wide.landscape, isFalse);
      expect(wide.scale, sceneMaxScale);
      expect(wide.offset.dx, closeTo((560 - 390 * 1.4) / 2, 1e-9));
    });
  });

  group('Teilchen auf der ganzen Fläche', () {
    const snow = SceneParticles(
      kind: ParticleKind.snow,
      count: 40,
      sprites: ModePair(['s.png'], ['s.png']),
      minSize: 6,
      maxSize: 12,
      minFallSeconds: 14,
      maxFallSeconds: 24,
    );
    const scene = Size(1280, 800);

    test('so dicht wie in der Szene', () {
      expect(particleCountFor(snow, scene, scene), 40);
      // Doppelt so hoch (Himmel darüber): doppelt so viele.
      expect(particleCountFor(snow, scene, const Size(1280, 1600)), 80);
      // Oben beschnitten: weniger, aufgerundet.
      expect(particleCountFor(snow, scene, const Size(1280, 592)), 30);
      expect(
        particleCountFor(snow, scene, const Size(100000, 100000)),
        maxParticles,
      );
    });

    test('mehr Teilchen behalten die ersten, Lage wächst mit der Breite', () {
      final few = seedParticles(snow, scene);
      final many = seedParticles(snow, const Size(2560, 800), count: 80);
      expect(many, hasLength(80));
      for (var i = 0; i < few.length; i++) {
        expect(many[i].x, closeTo(few[i].x * 2, 1e-9));
        expect(many[i].start, few[i].start);
      }
    });

    test('auf höherer Fläche gleich schnell', () {
      final p = seedParticles(snow, scene).first;
      const tall = Size(1280, 1600);
      // Strecke in 0,1 s, auch über das Neubeginnen oben hinweg.
      double speed(Size area, {double? fallHeight}) {
        final travel = area.height + 2 * p.size;
        final y0 = particleAt(p, area, 0, fallHeight: fallHeight).center.dy;
        final y1 = particleAt(p, area, 0.1, fallHeight: fallHeight).center.dy;
        return (y1 - y0 + travel) % travel;
      }

      final inScene = speed(scene);
      expect(speed(tall, fallHeight: 800), closeTo(inScene, 1e-9));
      // Ohne fallHeight gilt fallSeconds für die ganze Fläche: doppelt so schnell.
      expect(speed(tall), greaterThan(inScene * 1.9));
    });
  });
}
