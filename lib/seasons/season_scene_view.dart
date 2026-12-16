/// Zeichnet eine animierte Saison-Szene (`assets/seasons/<saison>/scene.json`) als Hintergrund.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_scene.dart';
// `Motion` heißt hier schon die Bewegung einer Ebene (season_scene.dart).
import 'package:fluffychat/widgets/motion.dart' as ui_motion;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';

/// Wie ds-seasons: höchstens 30 Bilder je Sekunde, alle Bewegungen auf einem gemeinsamen Raster von 1/30 s.
const seasonFramesPerSecond = 30;

/// Animierte Szene einer Saison auf der ganzen Fläche: an die Breite angepasst, unten verankert, Himmel und Boden über
/// die Szene hinaus fortgesetzt (siehe [fitScene] und [paintSeasonScene]).
///
/// Querformat ab [sceneLandscapeMinWidth] Breite, sonst Hochformat. Bei „Animationen reduzieren“
/// ([MediaQuery.disableAnimationsOf]) steht alles still. Fehlen Dateien, zeigt das Widget nichts.
class SeasonSceneView extends StatefulWidget {
  final Season season;
  final bool dark;

  const SeasonSceneView({required this.season, required this.dark, super.key});

  @override
  State<SeasonSceneView> createState() => _SeasonSceneViewState();
}

/// Wie lange eine neue Szene über die alte blendet (Saison, hell/dunkel,
/// Vorschau in den Einstellungen) und die erste einblendet.
const seasonSceneFade = Duration(milliseconds: 300);

class _SeasonSceneViewState extends State<SeasonSceneView>
    with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _time = ValueNotifier<double>(0);
  int _step = -1;

  SeasonSceneImages? _images;

  /// Die alte Szene, solange die neue über sie blendet.
  SeasonSceneImages? _previous;
  late final AnimationController _fade = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status != AnimationStatus.completed || _previous == null) return;
      setState(() {
        _previous?.dispose();
        _previous = null;
      });
    });
  late final _fadeCurve = CurvedAnimation(
    parent: _fade,
    curve: ui_motion.Motion.curve,
  );
  ({AssetBundle bundle, Season season, bool dark, bool landscape})? _wanted;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _updateTicker();
  }

  void _onTick(Duration elapsed) {
    final step = elapsed.inMicroseconds * seasonFramesPerSecond ~/ 1000000;
    if (step == _step) return;
    _step = step;
    _time.value = step / seasonFramesPerSecond;
  }

  void _updateTicker() {
    final run = !_still && _images != null;
    if (run && !_ticker.isActive) {
      _step = -1;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
    if (_still) _time.value = 0;
  }

  /// Lädt die Szene, wenn sich Saison, Modus oder Ausrichtung geändert haben; die alte bleibt bis dahin stehen.
  void _load({required bool landscape}) {
    final wanted = (
      bundle: DefaultAssetBundle.of(context),
      season: widget.season,
      dark: widget.dark,
      landscape: landscape,
    );
    if (wanted == _wanted) return;
    _wanted = wanted;
    loadSeasonScene(
      wanted.bundle,
      wanted.season,
      dark: wanted.dark,
      landscape: wanted.landscape,
    ).then((images) {
      if (!mounted || _wanted != wanted) {
        images?.dispose();
        return;
      }
      // Die neue Szene blendet über die alte (die erste aus dem Nichts),
      // statt umzuspringen.
      setState(() {
        _previous?.dispose();
        _previous = _images;
        _images = images;
      });
      _fade.duration = ui_motion.Motion.of(context, seasonSceneFade);
      _fade.forward(from: 0);
      _updateTicker();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fadeCurve.dispose();
    _fade.dispose();
    _time.dispose();
    _images?.dispose();
    _images = null;
    _previous?.dispose();
    _previous = null;
    super.dispose();
  }

  Widget _layer(SeasonSceneImages images) => RepaintBoundary(
    key: ObjectKey(images),
    child: CustomPaint(
      size: Size.infinite,
      painter: SeasonScenePainter(images: images, time: _time, still: _still),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      _load(landscape: sceneLandscapeFor(size));
      final images = _images;
      if (images == null) return const SizedBox.expand();
      final previous = _previous;
      return Stack(
        // Ohne Directionality nutzbar (Hintergrund, Tests).
        alignment: Alignment.topLeft,
        fit: StackFit.expand,
        children: [
          ?previous == null ? null : _layer(previous),
          FadeTransition(opacity: _fadeCurve, child: _layer(images)),
        ],
      );
    },
  );
}

/// Zeichnet geladene Bilder einer Szene; neu gezeichnet wird, wenn sich [time] ändert.
class SeasonScenePainter extends CustomPainter {
  final SeasonSceneImages images;
  final ValueListenable<double> time;
  final bool still;

  SeasonScenePainter({
    required this.images,
    required this.time,
    required this.still,
  }) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) =>
      paintSeasonScene(canvas, size, images, time.value, still: still);

  @override
  bool shouldRepaint(SeasonScenePainter old) =>
      old.images != images || old.time != time || old.still != still;
}

/// Zeichnet die Szene zur Zeit [t] (Sekunden) auf eine Fläche der Größe [size]. Auch für Vorschau-Bilder ohne Widget.
///
/// Die Szene liegt nach [fitScene]. Bleibt über ihr Platz, geht der Himmel in der Farbe der obersten Zeile des
/// Hintergrunds weiter. Seitlich setzt sich der Hintergrund gespiegelt fort (höchstens [sceneMirrorShare] der
/// Szenenbreite, siehe [_paintMirrored]); was dann noch frei ist, bekommt einen senkrechten Verlauf aus dem
/// Hintergrund ([SceneFillColors.rows]). Die Teilchen fallen über die ganze Fläche.
void paintSeasonScene(
  Canvas canvas,
  Size size,
  SeasonSceneImages images,
  double t, {
  bool still = false,
}) {
  final orientation = images.orientation;
  final dark = images.dark;
  final fit = fitScene(orientation.size, size);
  final imagePaint = Paint()..filterQuality = FilterQuality.medium;

  canvas.save();
  canvas.clipRect(Offset.zero & size);
  final background = images.background;
  // Seitlich frei (je Seite gleich, die Szene liegt mittig), in Szeneneinheiten.
  final side = math.max(0.0, -fit.visible.left);
  final mirror = background == null
      ? 0.0
      : math.min(side, orientation.size.width * sceneMirrorShare);
  final fill = images.fill;
  if (fill != null) _paintFill(canvas, size, fit.offset, fill);
  canvas.translate(fit.offset.dx, fit.offset.dy);
  canvas.scale(fit.scale);

  if (background != null) {
    // Ohne Kantenglättung schließen Szene und Spiegelstreifen ohne Haarlinie aneinander.
    final backgroundPaint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = false;
    if (mirror > 0) {
      _paintMirrored(
        canvas,
        background,
        orientation.size,
        mirror,
        backgroundPaint,
        fade: mirror < side,
      );
    }
    canvas.drawImageRect(
      background,
      _bounds(background),
      Offset.zero & orientation.size,
      backgroundPaint,
    );
  }

  for (final layer in orientation.layers) {
    if (!layer.showsIn(dark: dark)) continue;
    final frames = layer.frames.of(dark: dark);
    if (frames.isEmpty) continue;
    final state = stateAt(layer, t, dark: dark, still: still);
    final spark = state.spark;
    if (spark != null) _paintSpark(canvas, spark);
    if (!state.visible) continue;
    final image = images.images[frames[state.frame % frames.length]];
    if (image == null) continue;
    final rect = state.rectOf(layer);
    final pivot =
        rect.topLeft +
        Offset(layer.anchor.dx * rect.width, layer.anchor.dy * rect.height);
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    if (state.rotation != 0) canvas.rotate(state.rotation);
    if (state.scale != 1) canvas.scale(state.scale);
    canvas.translate(-pivot.dx, -pivot.dy);
    canvas.drawImageRect(
      image,
      _bounds(image),
      rect,
      _withOpacity(imagePaint, state.opacity),
    );
    canvas.restore();
  }

  // Teilchen über die ganze Fläche (in Szeneneinheiten), so schnell wie in der Szene.
  final field = fit.visible;
  final sprites = images.scene.particles?.sprites.of(dark: dark) ?? const [];
  if (sprites.isNotEmpty) {
    for (final p in images.particlesFor(field.size)) {
      final image = images.images[sprites[p.sprite % sprites.length]];
      if (image == null) continue;
      final at = particleAt(
        p,
        field.size,
        still ? 0 : t,
        fallHeight: orientation.size.height,
      );
      final center = field.topLeft + at.center;
      final aspect = image.height / image.width;
      final w = aspect > 1 ? p.size / aspect : p.size;
      final h = aspect > 1 ? p.size : p.size * aspect;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      if (at.rotation != 0) canvas.rotate(at.rotation);
      canvas.drawImageRect(
        image,
        _bounds(image),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        imagePaint,
      );
      canvas.restore();
    }
  }
  canvas.restore();
}

/// Füllt, was neben und über der Szene frei bleibt: oben die Himmelsfarbe, seitlich der senkrechte Verlauf aus dem
/// Hintergrund (darüber liegen meist die Spiegelstreifen, siehe [_paintMirrored]). [offset] ist die linke obere Ecke
/// der Szene auf der Fläche; die Szene ist unten bündig. Die Flächen reichen ein Pixel unter die Szene, damit an der
/// Kante keine Haarlinie bleibt.
void _paintFill(Canvas canvas, Size size, Offset offset, SceneFillColors fill) {
  final top = offset.dy;
  final side = offset.dx;
  if (top > 0) {
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, top + 1),
      Paint()..color = fill.top,
    );
  }
  if (side > 0) {
    final rows = fill.rows;
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, top),
        Offset(0, size.height),
        rows,
        [for (var i = 0; i < rows.length; i++) i / (rows.length - 1)],
      );
    final y = math.max(0.0, top);
    canvas.drawRect(Rect.fromLTRB(0, y, side + 1, size.height), paint);
    canvas.drawRect(
      Rect.fromLTRB(size.width - side - 1, y, size.width, size.height),
      paint,
    );
  }
}

/// So viel der Szenenbreite geht der Hintergrund seitlich höchstens gespiegelt weiter; weiter innen stehen Hütte und
/// Figuren, die sollen nicht doppelt erscheinen.
const sceneMirrorShare = 0.1;

/// Setzt den Hintergrund links und rechts als Spiegelbild seines Randstreifens fort, je [width] Szeneneinheiten
/// breit: Hügel und Bäume laufen ohne Kante weiter. Mit [fade] reicht der Streifen nicht bis an den Rand der Fläche;
/// er blendet dann nach außen in den Verlauf darunter aus. Der Pinsel zeichnet in Szeneneinheiten.
void _paintMirrored(
  Canvas canvas,
  ui.Image image,
  Size scene,
  double width,
  Paint paint, {
  required bool fade,
}) {
  final k = image.width / scene.width;
  final source = width * k;
  final height = image.height.toDouble();
  // Links an x = 0 gespiegelt, rechts an x = Szenenbreite.
  for (final left in [true, false]) {
    final strip = left
        ? Rect.fromLTWH(-width, 0, width, scene.height)
        : Rect.fromLTWH(scene.width, 0, width, scene.height);
    if (fade) canvas.saveLayer(strip, Paint());
    canvas.save();
    canvas.translate(left ? 0 : 2 * scene.width, 0);
    canvas.scale(-1, 1);
    canvas.drawImageRect(
      image,
      left
          ? Rect.fromLTWH(0, 0, source, height)
          : Rect.fromLTWH(image.width - source, 0, source, height),
      left
          ? Rect.fromLTWH(0, 0, width, scene.height)
          : Rect.fromLTWH(scene.width - width, 0, width, scene.height),
      paint,
    );
    canvas.restore();
    if (fade) {
      // Äußere Hälfte des Streifens: von voll (innen) nach durchsichtig (außen).
      final outer = left ? strip.left : strip.right;
      final middle = strip.center.dx;
      canvas.drawRect(
        strip,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(Offset(outer, 0), Offset(middle, 0), [
            Colors.transparent,
            Colors.black, // theme-ok: Maske, nur die Deckkraft zählt
          ]),
      );
      canvas.restore();
    }
  }
}

Rect _bounds(ui.Image image) =>
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

/// Bilder übernehmen die Deckkraft aus der Farbe des Pinsels; deren Farbton zählt bei Bildern nicht.
Paint _withOpacity(Paint base, double opacity) => opacity >= 1
    ? base
    : (Paint()
        ..filterQuality = base.filterQuality
        ..color = Colors.black.withValues(alpha: opacity));

/// Der aufsteigende Funke beim Feuerwerk: ein heller Punkt mit leichtem Schein.
void _paintSpark(Canvas canvas, Offset center) {
  canvas.drawCircle(
    center,
    5,
    Paint()
      ..color = Colors.white
          .withValues(alpha: 0.45) // theme-ok: Grafik
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
  canvas.drawCircle(
    center,
    2,
    Paint()..color = Colors.white, // theme-ok: Grafik
  );
}

/// Farben aus dem Hintergrundbild einer Szene, mit denen [paintSeasonScene] Himmel und Boden über die Szene hinaus
/// fortsetzt. Sie stammen aus der Grafik und gehören nicht ins Theme.
class SceneFillColors {
  /// Mittel der obersten Pixelzeile: der Himmel über der Szene.
  final Color top;

  /// Mittel der untersten Pixelzeile: der Boden.
  final Color bottom;

  /// Von oben nach unten je eine Farbe für gleichmäßig verteilte Zeilen, die erste ist [top], die letzte [bottom].
  /// Dazwischen die häufigste Farbe der Zeile, also Himmel oder Schnee statt Bäumen und Hütte. Daraus wird der
  /// senkrechte Verlauf für breite seitliche Ränder.
  final List<Color> rows;

  const SceneFillColors({
    required this.top,
    required this.bottom,
    required this.rows,
  });
}

/// Wie viele Zeilen [sceneFillColorsOf] für den seitlichen Verlauf misst.
const sceneFillRows = 32;

/// Liest die Füllfarben aus den Pixeln eines Bildes im Format [ui.ImageByteFormat.rawStraightRgba] ([width] ×
/// [height]).
SceneFillColors sceneFillColorsOf(Uint8List rgba, int width, int height) {
  // Höchstens etwa 256 Pixel je Zeile reichen für Mittel und häufigste Farbe.
  final step = math.max(1, width ~/ 256);

  Color average(int y) {
    var r = 0, g = 0, b = 0, n = 0;
    for (var x = 0; x < width; x += step) {
      final i = (y * width + x) * 4;
      r += rgba[i];
      g += rgba[i + 1];
      b += rgba[i + 2];
      n++;
    }
    return _opaque(r ~/ n, g ~/ n, b ~/ n);
  }

  /// Die häufigste Farbe der Zeile: Pixel grob in Fächer sortiert (je Kanal 16 Stufen), vom vollsten Fach das Mittel.
  /// So bleibt es Himmel oder Schnee, auch wo Bäume und Hügel die Zeile kreuzen.
  Color dominant(int y) {
    final sums = <int, List<int>>{};
    for (var x = 0; x < width; x += step) {
      final i = (y * width + x) * 4;
      final key =
          (rgba[i] >> 4) << 8 | (rgba[i + 1] >> 4) << 4 | rgba[i + 2] >> 4;
      final sum = sums[key] ??= [0, 0, 0, 0];
      sum[0] += rgba[i];
      sum[1] += rgba[i + 1];
      sum[2] += rgba[i + 2];
      sum[3]++;
    }
    final best = sums.values.reduce((a, b) => b[3] > a[3] ? b : a);
    return _opaque(best[0] ~/ best[3], best[1] ~/ best[3], best[2] ~/ best[3]);
  }

  final top = average(0);
  final bottom = average(height - 1);
  final count = math.max(2, math.min(sceneFillRows, height));
  return SceneFillColors(
    top: top,
    bottom: bottom,
    rows: [
      for (var k = 0; k < count; k++)
        k == 0
            ? top
            : k == count - 1
            ? bottom
            : dominant((k * (height - 1) / (count - 1)).round()),
    ],
  );
}

Color _opaque(int r, int g, int b) =>
    Color.fromARGB(255, r, g, b); // theme-ok: Farbe aus der Grafik

/// Die geladenen Bilder einer Szene für eine Darstellung und Ausrichtung. [dispose] gibt sie frei.
class SeasonSceneImages {
  final SeasonScene scene;
  final SceneOrientation orientation;
  final bool dark;
  final ui.Image? background;

  /// Farben zum Fortsetzen von Himmel und Boden; null ohne Hintergrund oder wenn er sich nicht lesen ließ.
  final SceneFillColors? fill;

  /// Alle Bilder nach Dateinamen (relativ zum Ordner der Saison).
  final Map<String, ui.Image> images;

  final void Function() _release;
  bool _disposed = false;

  ({Size area, List<Particle> particles})? _particles;

  SeasonSceneImages._({
    required this.scene,
    required this.orientation,
    required this.dark,
    required this.background,
    required this.fill,
    required this.images,
    required void Function() release,
  }) : _release = release;

  /// Die Teilchen für eine Fläche von [area] Szeneneinheiten, so dicht wie in der Szene ([particleCountFor]) und
  /// immer gleich verteilt; neu verteilt nur, wenn sich die Fläche ändert.
  List<Particle> particlesFor(Size area) {
    final spec = scene.particles;
    if (spec == null) return const [];
    final cached = _particles;
    if (cached != null && cached.area == area) return cached.particles;
    final particles = seedParticles(
      spec,
      area,
      count: particleCountFor(spec, orientation.size, area),
    );
    _particles = (area: area, particles: particles);
    return particles;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _release();
  }
}

/// Lädt `scene.json` einer Saison und dekodiert die Bilder, die für [dark] und die Ausrichtung gebraucht werden. Gibt
/// null zurück (mit Log-Meldung), wenn eine Datei fehlt oder kaputt ist.
Future<SeasonSceneImages?> loadSeasonScene(
  AssetBundle bundle,
  Season season, {
  required bool dark,
  required bool landscape,
}) async {
  final dir = seasonDir(season);
  final SeasonScene scene;
  try {
    scene = SeasonScene.parse(await bundle.loadString('${dir}scene.json'));
  } catch (e) {
    Logs().w('[Saison] Keine Szene für ${season.name}', e);
    return null;
  }
  final orientation = scene.orientation(landscape: landscape);
  if (orientation == null) {
    Logs().w('[Saison] ${season.name} hat keine Ausrichtung');
    return null;
  }
  final backgroundName = orientation.background.of(dark: dark);
  final particles = scene.particles;
  final names = <String>{
    ?backgroundName,
    for (final layer in orientation.layers)
      if (layer.showsIn(dark: dark)) ...layer.frames.of(dark: dark),
    if (particles != null && particles.kind != ParticleKind.none)
      ...particles.sprites.of(dark: dark),
  };
  final loaded = <String, ui.Image>{};
  var failed = false;
  await Future.wait([
    for (final name in names)
      _SceneImageCache.acquire(bundle, '$dir$name').then(
        (image) => loaded[name] = image,
        onError: (Object e) {
          failed = true;
          Logs().w('[Saison] Bild $dir$name fehlt', e);
        },
      ),
  ]);
  void release() {
    for (final entry in loaded.entries) {
      _SceneImageCache.release(bundle, '$dir${entry.key}', entry.value);
    }
  }

  if (failed) {
    release();
    return null;
  }
  final background = backgroundName == null ? null : loaded[backgroundName];
  return SeasonSceneImages._(
    scene: scene,
    orientation: orientation,
    dark: dark,
    background: background,
    fill: background == null
        ? null
        : await _SceneImageCache.fillColors(
            bundle,
            '$dir$backgroundName',
            background,
          ),
    images: loaded,
    release: release,
  );
}

/// Jedes Bild wird einmal dekodiert; jeder Nutzer bekommt einen eigenen Griff ([ui.Image.clone]). Wenn der letzte
/// Griff zurückgegeben ist, wird das Bild freigegeben.
abstract final class _SceneImageCache {
  static final _byBundle = Expando<Map<String, _CacheEntry>>();

  static Future<ui.Image> acquire(AssetBundle bundle, String path) async {
    final entries = _byBundle[bundle] ??= {};
    final entry = entries[path] ??= _CacheEntry(_decode(bundle, path));
    entry.refs++;
    try {
      return (await entry.image).clone();
    } catch (_) {
      if (--entry.refs == 0 && entries[path] == entry) entries.remove(path);
      rethrow;
    }
  }

  /// Die Füllfarben des Bildes unter [path], einmal je dekodiertem Bild gelesen; [handle] ist ein gehaltener Griff
  /// darauf. Null, wenn sich die Pixel nicht lesen lassen.
  static Future<SceneFillColors?> fillColors(
    AssetBundle bundle,
    String path,
    ui.Image handle,
  ) {
    final entry = _byBundle[bundle]?[path];
    if (entry == null) return _readFillColors(handle, path);
    return entry.fill ??= _readFillColors(handle, path);
  }

  static Future<SceneFillColors?> _readFillColors(
    ui.Image image,
    String path,
  ) async {
    try {
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (data == null || image.width == 0 || image.height == 0) return null;
      return sceneFillColorsOf(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        image.width,
        image.height,
      );
    } catch (e) {
      Logs().w('[Saison] Farben von $path nicht lesbar', e);
      return null;
    }
  }

  static void release(AssetBundle bundle, String path, ui.Image handle) {
    handle.dispose();
    final entries = _byBundle[bundle];
    final entry = entries?[path];
    if (entries == null || entry == null) return;
    if (--entry.refs > 0) return;
    entries.remove(path);
    unawaited(entry.image.then((image) => image.dispose(), onError: (_) {}));
  }

  static Future<ui.Image> _decode(AssetBundle bundle, String path) async {
    final data = await bundle.load(path);
    final buffer = await ui.ImmutableBuffer.fromUint8List(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}

class _CacheEntry {
  final Future<ui.Image> image;
  Future<SceneFillColors?>? fill;
  int refs = 0;

  _CacheEntry(this.image);
}

/// Für Tests: wie viele Bilder gerade im Speicher liegen.
@visibleForTesting
int debugSeasonImageCount(AssetBundle bundle) =>
    _SceneImageCache._byBundle[bundle]?.length ?? 0;
