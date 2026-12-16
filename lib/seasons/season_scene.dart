/// Modell der animierten Saison-Szenen (`assets/seasons/<saison>/scene.json`) und ihre Bewegung als reine Funktionen.
///
/// Eine Szene hat je Ausrichtung (Hochformat 390×844, Querformat 1280×800 Szeneneinheiten, Ursprung oben links) einen
/// Hintergrund und Ebenen; dazu optional fallende Teilchen (Schnee, Blätter, Blüten). Jede Ebene ruht in ihrem `rect`
/// und bewegt sich nach ihrer `motion`-Liste; [stateAt] rechnet daraus den Zustand zu einer Zeit. Welche Ausrichtung
/// eine Fläche bekommt und wie die Szene darauf liegt, sagen [sceneLandscapeFor] und [fitScene]. Gezeichnet wird in
/// `season_scene_view.dart`.
///
/// Zeiten sind Sekunden. `phase` ist ebenfalls in Sekunden und verschiebt den Zyklus nach vorn, wie eine negative
/// `animation-delay` bei ds-seasons: Eine Bewegung mit `phase: 0.3` steht bei t = 0 dort, wo eine ohne Phase bei
/// t = 0,3 steht.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:matrix/matrix_api_lite/utils/logs.dart';

/// Ein Wert je Darstellung (hell und dunkel).
class ModePair<T> {
  final T light;
  final T dark;

  const ModePair(this.light, this.dark);

  T of({required bool dark}) => dark ? this.dark : light;
}

enum ParticleKind { none, snow, leaves, petals }

/// Fallende Teilchen über der ganzen Szene.
class SceneParticles {
  final ParticleKind kind;
  final int count;

  /// Dateinamen der Teilchen-Bilder je Modus; jedes Teilchen nimmt eines davon.
  final ModePair<List<String>> sprites;

  /// Kantenlänge in Szeneneinheiten (die längere Seite des Bildes), zufällig in diesem Bereich.
  final double minSize;
  final double maxSize;

  /// Zeit für einmal von oben nach unten, zufällig in diesem Bereich.
  final double minFallSeconds;
  final double maxFallSeconds;

  const SceneParticles({
    required this.kind,
    required this.count,
    required this.sprites,
    required this.minSize,
    required this.maxSize,
    required this.minFallSeconds,
    required this.maxFallSeconds,
  });

  /// Blätter und Blüten drehen sich beim Fallen, Schnee nicht.
  bool get spins => kind == ParticleKind.leaves || kind == ParticleKind.petals;

  factory SceneParticles.fromJson(Map<String, Object?> json) {
    final kindName = json['kind'] as String? ?? 'none';
    final kind = ParticleKind.values.asNameMap()[kindName];
    if (kind == null) {
      Logs().w('[Saison] Unbekannte Teilchen „$kindName“, keine Teilchen');
    }
    final size = _range(json['size'], 6, 12);
    final fall = _range(json['fallSeconds'], 14, 24);
    return SceneParticles(
      kind: kind ?? ParticleKind.none,
      count: (json['count'] as num? ?? 0).toInt().clamp(0, 500),
      sprites: _modeLists(json['sprites']),
      minSize: size.$1,
      maxSize: size.$2,
      minFallSeconds: math.max(0.1, fall.$1),
      maxFallSeconds: math.max(0.1, fall.$2),
    );
  }
}

/// Eine Bewegung aus der `motion`-Liste einer Ebene.
sealed class Motion {
  const Motion();

  /// Liest einen Eintrag; unbekannte Typen ergeben null (mit Log-Meldung).
  static Motion? fromJson(Map<String, Object?> json) {
    double n(String key, [double fallback = 0]) =>
        (json[key] as num?)?.toDouble() ?? fallback;
    double seconds(String key) => math.max(0.001, n(key, 1));
    final phase = n('phase');
    final type = json['type'];
    switch (type) {
      case 'cross':
        return CrossMotion(
          period: seconds('period'),
          active: n('active'),
          delay: n('delay'),
          from: _offset(json['from']),
          to: _offset(json['to']),
        );
      case 'bob':
        return BobMotion(
          amp: n('amp'),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'hop':
        return HopMotion(
          height: n('height'),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'sway':
        return SwayMotion(
          deg: n('deg'),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'drift':
        return DriftMotion(
          dx: n('dx'),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'glow':
        return GlowMotion(
          min: n('min'),
          max: n('max', 1),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'blink':
        return BlinkMotion(
          seconds: seconds('seconds'),
          on: n('on', 0.5),
          phase: phase,
        );
      case 'rise':
        return RiseMotion(
          dy: n('dy'),
          seconds: seconds('seconds'),
          phase: phase,
        );
      case 'burst':
        return BurstMotion(
          period: seconds('period'),
          delay: n('delay'),
          rocket: n('rocket'),
          bloom: n('bloom'),
          from: _offset(json['from']),
        );
    }
    Logs().w('[Saison] Unbekannte Bewegung „$type“ übergangen');
    return null;
  }
}

/// Läuft einmal je Periode im Fenster `[delay, delay + active)` mit der linken oberen Ecke linear von [from] nach
/// [to]; sonst unsichtbar.
class CrossMotion extends Motion {
  final double period;
  final double active;
  final double delay;
  final Offset from;
  final Offset to;

  const CrossMotion({
    required this.period,
    required this.active,
    required this.delay,
    required this.from,
    required this.to,
  });
}

/// Senkrechter Sinus um [amp].
class BobMotion extends Motion {
  final double amp;
  final double seconds;
  final double phase;

  const BobMotion({required this.amp, required this.seconds, this.phase = 0});
}

/// Hüpfen: einmal je Zyklus um [height] nach oben (`-height·|sin|`).
class HopMotion extends Motion {
  final double height;
  final double seconds;
  final double phase;

  const HopMotion({
    required this.height,
    required this.seconds,
    this.phase = 0,
  });
}

/// Drehung um den Anker als Sinus mit [deg] Grad Ausschlag.
class SwayMotion extends Motion {
  final double deg;
  final double seconds;
  final double phase;

  const SwayMotion({required this.deg, required this.seconds, this.phase = 0});
}

/// Waagerecht hin und her als Sinus um [dx].
class DriftMotion extends Motion {
  final double dx;
  final double seconds;
  final double phase;

  const DriftMotion({required this.dx, required this.seconds, this.phase = 0});
}

/// Deckkraft weich zwischen [min] und [max]; bei t = 0 ohne Phase steht sie auf [min].
class GlowMotion extends Motion {
  final double min;
  final double max;
  final double seconds;
  final double phase;

  const GlowMotion({
    required this.min,
    required this.max,
    required this.seconds,
    this.phase = 0,
  });
}

/// Deckkraft 1 im Anteil [on] am Anfang jedes Zyklus, sonst 0.
class BlinkMotion extends Motion {
  final double seconds;
  final double on;
  final double phase;

  const BlinkMotion({required this.seconds, required this.on, this.phase = 0});
}

/// Im Zyklus linear um [dy] versetzt, die Deckkraft geht dabei von 1 auf 0 (Rauch).
class RiseMotion extends Motion {
  final double dy;
  final double seconds;
  final double phase;

  const RiseMotion({required this.dy, required this.seconds, this.phase = 0});
}

/// Feuerwerk: in `[delay, delay + rocket)` jeder Periode steigt ein Funke von [from] zur Mitte des `rect`, danach
/// wächst die Ebene in [bloom] Sekunden von Maßstab 0,2 auf 1 und blendet dabei von 1 auf 0 aus; sonst unsichtbar.
class BurstMotion extends Motion {
  final double period;
  final double delay;
  final double rocket;
  final double bloom;
  final Offset from;

  const BurstMotion({
    required this.period,
    required this.delay,
    required this.rocket,
    required this.bloom,
    required this.from,
  });
}

/// Eine Ebene der Szene.
class SceneLayer {
  final String id;

  /// Dateinamen der Einzelbilder je Modus.
  final ModePair<List<String>> frames;

  /// Bei mehr als einem Einzelbild: so lange bleibt jedes stehen.
  final double frameSeconds;

  /// Ruhelage in Szeneneinheiten.
  final Rect rect;

  /// Drehpunkt als Anteil von [rect].
  final Offset anchor;

  final bool inLight;
  final bool inDark;
  final List<Motion> motion;

  const SceneLayer({
    required this.id,
    required this.frames,
    required this.rect,
    this.frameSeconds = 1,
    this.anchor = const Offset(0.5, 0.5),
    this.inLight = true,
    this.inDark = true,
    this.motion = const [],
  });

  bool showsIn({required bool dark}) => dark ? inDark : inLight;

  /// Läuft durchs Bild (`cross`) oder ist ein Feuerwerk (`burst`): in Ruhe ausgeblendet.
  bool get onlyWhenMoving =>
      motion.any((m) => m is CrossMotion || m is BurstMotion);

  factory SceneLayer.fromJson(Map<String, Object?> json) {
    final modes = (json['modes'] as List?)?.cast<String>();
    final rect = _numbers(json['rect'], 4);
    final anchor = json['anchor'] == null
        ? const Offset(0.5, 0.5)
        : _offset(json['anchor']);
    return SceneLayer(
      id: json['id'] as String? ?? '',
      frames: _modeLists(json['frames']),
      frameSeconds: math.max(
        0.001,
        (json['frameSeconds'] as num?)?.toDouble() ?? 1,
      ),
      rect: Rect.fromLTWH(rect[0], rect[1], rect[2], rect[3]),
      anchor: anchor,
      inLight: modes == null || modes.contains('light'),
      inDark: modes == null || modes.contains('dark'),
      motion: [
        for (final m in (json['motion'] as List? ?? const []))
          ?Motion.fromJson((m as Map).cast<String, Object?>()),
      ],
    );
  }
}

/// Hoch- oder Querformat einer Szene.
class SceneOrientation {
  /// Größe in Szeneneinheiten.
  final Size size;

  /// Dateiname des Hintergrunds je Modus, null ohne Hintergrund.
  final ModePair<String?> background;

  /// Hinten zuerst.
  final List<SceneLayer> layers;

  const SceneOrientation({
    required this.size,
    required this.background,
    this.layers = const [],
  });

  factory SceneOrientation.fromJson(Map<String, Object?> json) {
    final size = _numbers(json['size'], 2);
    final background =
        (json['background'] as Map?)?.cast<String, Object?>() ?? const {};
    return SceneOrientation(
      size: Size(size[0], size[1]),
      background: ModePair(
        background['light'] as String?,
        background['dark'] as String?,
      ),
      layers: [
        for (final l in (json['layers'] as List? ?? const []))
          SceneLayer.fromJson((l as Map).cast<String, Object?>()),
      ],
    );
  }
}

/// Inhalt einer `scene.json`.
class SeasonScene {
  final String season;
  final SceneParticles? particles;
  final SceneOrientation? portrait;
  final SceneOrientation? landscape;

  const SeasonScene({
    required this.season,
    this.particles,
    this.portrait,
    this.landscape,
  });

  /// Die Ausrichtung für eine Fläche; fehlt die passende, gilt die andere.
  SceneOrientation? orientation({required bool landscape}) =>
      landscape ? (this.landscape ?? portrait) : (portrait ?? this.landscape);

  /// Liest eine `scene.json`; wirft [FormatException] oder einen [TypeError] bei kaputtem Inhalt.
  static SeasonScene parse(String source) {
    final json = jsonDecode(source);
    if (json is! Map) throw const FormatException('scene.json ist kein Objekt');
    return SeasonScene.fromJson(json.cast<String, Object?>());
  }

  factory SeasonScene.fromJson(Map<String, Object?> json) {
    final orientations =
        (json['orientations'] as Map?)?.cast<String, Object?>() ?? const {};
    SceneOrientation? read(String key) {
      final o = orientations[key];
      return o is Map
          ? SceneOrientation.fromJson(o.cast<String, Object?>())
          : null;
    }

    final particles = json['particles'];
    return SeasonScene(
      season: json['season'] as String? ?? '',
      particles: particles is Map
          ? SceneParticles.fromJson(particles.cast<String, Object?>())
          : null,
      portrait: read('portrait'),
      landscape: read('landscape'),
    );
  }
}

/// Zustand einer Ebene zu einer Zeit.
class LayerState {
  /// Versatz der Ebene gegenüber ihrer Ruhelage (`rect`), in Szeneneinheiten.
  final Offset offset;

  /// Drehung um den Anker im Bogenmaß.
  final double rotation;

  /// Maßstab um den Anker.
  final double scale;

  /// Deckkraft 0…1; bei 0 wird die Ebene nicht gezeichnet.
  final double opacity;

  /// Index des Einzelbilds in der Liste des Modus.
  final int frame;

  /// Mitte des aufsteigenden Funkens beim Feuerwerk (`burst`), in Szeneneinheiten; sonst null.
  final Offset? spark;

  const LayerState({
    this.offset = Offset.zero,
    this.rotation = 0,
    this.scale = 1,
    this.opacity = 1,
    this.frame = 0,
    this.spark,
  });

  bool get visible => opacity > 0;

  /// Wo die Ebene liegt, vor Drehung und Maßstab.
  Rect rectOf(SceneLayer layer) => layer.rect.shift(offset);
}

/// Zyklusanteil 0…1 einer Bewegung mit Phase.
double _cycle(double t, double seconds, double phase) =>
    _frac((t + phase) / seconds);

double _frac(double x) => x - x.floorToDouble();

/// Rest von [x] modulo [m], immer ≥ 0.
double _mod(double x, double m) => x - m * (x / m).floorToDouble();

/// Zustand der Ebene [layer] zur Zeit [t] (Sekunden). Die Wirkungen der Bewegungen addieren sich, Deckkraft und
/// Maßstab multiplizieren sich. Mit [still] steht alles: die Ebene liegt in Ruhe, `cross`- und `burst`-Ebenen sind
/// ausgeblendet (für „Animationen reduzieren“). [dark] wählt die Liste der Einzelbilder.
LayerState stateAt(
  SceneLayer layer,
  double t, {
  bool dark = false,
  bool still = false,
}) {
  if (still) {
    var opacity = layer.onlyWhenMoving ? 0.0 : 1.0;
    for (final m in layer.motion) {
      if (m is GlowMotion) opacity *= m.max.clamp(0.0, 1.0);
    }
    return LayerState(opacity: opacity);
  }
  var dx = 0.0;
  var dy = 0.0;
  var rotation = 0.0;
  var scale = 1.0;
  var opacity = 1.0;
  Offset? spark;
  for (final m in layer.motion) {
    switch (m) {
      case CrossMotion():
        final u = _mod(t - m.delay, m.period);
        if (u < m.active && m.active > 0) {
          final p = Offset.lerp(m.from, m.to, u / m.active)!;
          dx += p.dx - layer.rect.left;
          dy += p.dy - layer.rect.top;
        } else {
          opacity = 0;
        }
      case BobMotion():
        dy += m.amp * math.sin(2 * math.pi * _cycle(t, m.seconds, m.phase));
      case HopMotion():
        dy -=
            m.height * math.sin(math.pi * _cycle(t, m.seconds, m.phase)).abs();
      case SwayMotion():
        rotation +=
            m.deg *
            math.pi /
            180 *
            math.sin(2 * math.pi * _cycle(t, m.seconds, m.phase));
      case DriftMotion():
        dx += m.dx * math.sin(2 * math.pi * _cycle(t, m.seconds, m.phase));
      case GlowMotion():
        final f = _cycle(t, m.seconds, m.phase);
        final k = 0.5 - 0.5 * math.cos(2 * math.pi * f);
        opacity *= (m.min + (m.max - m.min) * k).clamp(0.0, 1.0);
      case BlinkMotion():
        if (_cycle(t, m.seconds, m.phase) >= m.on) opacity = 0;
      case RiseMotion():
        final f = _cycle(t, m.seconds, m.phase);
        dy += m.dy * f;
        opacity *= 1 - f;
      case BurstMotion():
        final u = _mod(t - m.delay, m.period);
        if (u < m.rocket) {
          spark = Offset.lerp(m.from, layer.rect.center, u / m.rocket);
          opacity = 0;
        } else if (u < m.rocket + m.bloom) {
          final q = (u - m.rocket) / m.bloom;
          scale *= 0.2 + 0.8 * q;
          opacity *= 1 - q;
        } else {
          opacity = 0;
        }
    }
  }
  final frameCount = layer.frames.of(dark: dark).length;
  // Etwas Spielraum, damit 1,2 / 0,4 nicht als 2,999… abgerundet wird.
  final frame = frameCount > 1
      ? (t / layer.frameSeconds + 1e-6).floor() % frameCount
      : 0;
  return LayerState(
    offset: Offset(dx, dy),
    rotation: rotation,
    scale: scale,
    opacity: opacity.clamp(0.0, 1.0),
    frame: frame,
    spark: spark,
  );
}

/// Ein fallendes Teilchen mit seinen festen, zufällig gewählten Werten.
class Particle {
  /// Waagerechte Mitte beim Start, in Szeneneinheiten.
  final double x;

  /// Wo im Fall es bei t = 0 steht, 0…1 (0 = gerade über dem oberen Rand).
  final double start;
  final double size;
  final double fallSeconds;

  /// Seitliches Schwingen.
  final double swayAmp;
  final double swaySeconds;
  final double swayPhase;

  /// Index in der Liste der Teilchen-Bilder.
  final int sprite;
  final double rotation;

  /// Drehung im Bogenmaß je Sekunde (nur Blätter und Blüten).
  final double spin;

  const Particle({
    required this.x,
    required this.start,
    required this.size,
    required this.fallSeconds,
    required this.swayAmp,
    required this.swaySeconds,
    required this.swayPhase,
    required this.sprite,
    required this.rotation,
    required this.spin,
  });
}

/// Fester Startwert, damit die Teilchen bei jedem Öffnen gleich verteilt sind.
const particleSeed = 20261215;

/// Höchstens so viele Teilchen, auch auf einer sehr großen Fläche.
const maxParticles = 500;

/// Wie viele Teilchen eine Fläche von [area] Szeneneinheiten bekommt: so dicht, wie [SceneParticles.count] auf der
/// ganzen Szene ([sceneSize]) liegen, aufgerundet und höchstens [maxParticles]. Über fortgesetztem Himmel schneit es
/// also genauso dicht wie in der Szene.
int particleCountFor(SceneParticles particles, Size sceneSize, Size area) {
  if (particles.kind == ParticleKind.none || sceneSize.isEmpty) return 0;
  final ratio =
      (area.width * area.height) / (sceneSize.width * sceneSize.height);
  // Etwas Spielraum, damit genau die Szenenfläche nicht durch Rundung ein Teilchen mehr bekommt.
  return (particles.count * ratio - 1e-9).ceil().clamp(0, maxParticles);
}

/// Verteilt [count] Teilchen (Vorgabe [SceneParticles.count]) über eine Fläche der Größe [area], immer gleich: Das
/// i-te Teilchen hat bei jeder Anzahl und Fläche dieselben Zufallswerte, nur die Lage wächst mit der Breite mit.
List<Particle> seedParticles(
  SceneParticles particles,
  Size area, {
  int? count,
}) {
  if (particles.kind == ParticleKind.none) return const [];
  final random = math.Random(particleSeed);
  double between(double a, double b) => a + (b - a) * random.nextDouble();
  final spins = particles.spins;
  return [
    for (var i = 0; i < (count ?? particles.count); i++)
      () {
        final size = between(particles.minSize, particles.maxSize);
        return Particle(
          x: random.nextDouble() * area.width,
          start: random.nextDouble(),
          size: size,
          fallSeconds: between(
            particles.minFallSeconds,
            particles.maxFallSeconds,
          ),
          swayAmp: spins ? between(12, 28) : between(3, 10),
          swaySeconds: spins ? between(3, 6) : between(2.5, 5),
          swayPhase: random.nextDouble(),
          sprite: random.nextInt(1 << 16),
          rotation: random.nextDouble() * 2 * math.pi,
          spin: spins ? between(0.6, 1.8) * (random.nextBool() ? 1 : -1) : 0,
        );
      }(),
  ];
}

/// Mitte und Drehung eines Teilchens zur Zeit [t] auf einer Fläche der Größe [area]: es fällt von über dem oberen bis
/// unter den unteren Rand und beginnt dann wieder oben.
///
/// `fallSeconds` gilt für die Höhe [fallHeight] (Vorgabe: die Höhe von [area]). Ist die Fläche höher, etwa weil über
/// der Szene Himmel liegt, braucht das Teilchen entsprechend länger und fällt so schnell wie in der Szene.
({Offset center, double rotation}) particleAt(
  Particle p,
  Size area,
  double t, {
  double? fallHeight,
}) {
  final travel = area.height + 2 * p.size;
  final seconds = fallHeight == null
      ? p.fallSeconds
      : p.fallSeconds * travel / (fallHeight + 2 * p.size);
  final y = -p.size + _frac(p.start + t / seconds) * travel;
  final x =
      p.x +
      p.swayAmp * math.sin(2 * math.pi * (t / p.swaySeconds + p.swayPhase));
  return (center: Offset(x, y), rotation: p.rotation + p.spin * t);
}

/// Ab dieser Breite (logische Pixel) bekommt eine Fläche das Querformat, darunter das Hochformat.
const sceneLandscapeMinWidth = 600.0;

/// So klein und so groß wird eine Szene höchstens gezeichnet (Pixel je Szeneneinheit). Größer wirken Hütte und
/// Figuren riesig, kleiner winzig.
const sceneMinScale = 0.6;
const sceneMaxScale = 1.4;

/// Querformat für eine Fläche der Größe [box]? Es zählt die Breite, nicht das Seitenverhältnis: Ein hoher, breiter
/// Chat am Mac oder ein iPad hochkant zeigen das Querformat, ein Handy das Hochformat.
bool sceneLandscapeFor(Size box) => box.width >= sceneLandscapeMinWidth;

/// Abbildung der Szene auf eine Fläche [box]: erst mit [scale] strecken, dann um [offset] verschieben.
///
/// Die Szene wird an die Breite angepasst (Breite / Szenenbreite), der Maßstab aber auf [sceneMinScale] bis
/// [sceneMaxScale] begrenzt; sie liegt waagerecht mittig und unten bündig. Ist die Fläche höher, bleibt oben Platz
/// (dort setzt der Maler den Himmel fort), ist sie niedriger, wird oben abgeschnitten. Ist sie breiter als die Szene im
/// größten Maßstab, bleibt seitlich Platz, ist sie schmaler als im kleinsten, wird seitlich abgeschnitten.
///
/// [visible] ist die ganze Fläche in Szeneneinheiten; unten fällt sie mit dem Boden der Szene zusammen. Darüber
/// fallen die Teilchen.
({double scale, Offset offset, Rect visible}) fitScene(
  Size sceneSize,
  Size box,
) {
  final scale = sceneSize.width <= 0
      ? 1.0
      : (box.width / sceneSize.width).clamp(sceneMinScale, sceneMaxScale);
  final offset = Offset(
    (box.width - sceneSize.width * scale) / 2,
    box.height - sceneSize.height * scale,
  );
  return (
    scale: scale,
    offset: offset,
    visible: Rect.fromLTWH(
      -offset.dx / scale,
      -offset.dy / scale,
      box.width / scale,
      box.height / scale,
    ),
  );
}

List<double> _numbers(Object? value, int count) {
  final list = (value as List).cast<num>();
  if (list.length < count) {
    throw FormatException('Erwartet $count Zahlen, bekommen ${list.length}');
  }
  return [for (final n in list.take(count)) n.toDouble()];
}

Offset _offset(Object? value) {
  final n = _numbers(value, 2);
  return Offset(n[0], n[1]);
}

(double, double) _range(Object? value, double min, double max) {
  if (value == null) return (min, max);
  final n = _numbers(value, 2);
  return (math.min(n[0], n[1]), math.max(n[0], n[1]));
}

ModePair<List<String>> _modeLists(Object? value) {
  final map = (value as Map?)?.cast<String, Object?>() ?? const {};
  List<String> read(String key) =>
      (map[key] as List?)?.cast<String>().toList() ?? const [];
  return ModePair(read('light'), read('dark'));
}
