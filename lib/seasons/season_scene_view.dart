/// Zeichnet eine animierte Saison-Szene (`assets/seasons/<saison>/scene.json`) als Hintergrund.
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_scene.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';

/// Wie ds-seasons: höchstens 30 Bilder je Sekunde, alle Bewegungen auf einem gemeinsamen Raster von 1/30 s.
const seasonFramesPerSecond = 30;

/// Animierte Szene einer Saison, wie [BoxFit.cover] auf die ganze Fläche gelegt und unten verankert.
///
/// Querformat, wenn die Fläche breiter als hoch ist, sonst Hochformat. Bei „Animationen reduzieren“
/// ([MediaQuery.disableAnimationsOf]) steht alles still. Fehlen Dateien, zeigt das Widget nichts.
class SeasonSceneView extends StatefulWidget {
  final Season season;
  final bool dark;

  const SeasonSceneView({required this.season, required this.dark, super.key});

  @override
  State<SeasonSceneView> createState() => _SeasonSceneViewState();
}

class _SeasonSceneViewState extends State<SeasonSceneView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final _time = ValueNotifier<double>(0);
  int _step = -1;

  SeasonSceneImages? _images;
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
      setState(() {
        _images?.dispose();
        _images = images;
      });
      _updateTicker();
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _images?.dispose();
    _images = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      _load(landscape: size.width > size.height);
      final images = _images;
      if (images == null) return const SizedBox.expand();
      return RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: SeasonScenePainter(
            images: images,
            time: _time,
            still: _still,
          ),
        ),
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
  canvas.translate(fit.offset.dx, fit.offset.dy);
  canvas.scale(fit.scale);

  final background = images.background;
  if (background != null) {
    canvas.drawImageRect(
      background,
      _bounds(background),
      Offset.zero & orientation.size,
      imagePaint,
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

  final particles = images.particles;
  final sprites = images.scene.particles?.sprites.of(dark: dark) ?? const [];
  if (sprites.isNotEmpty) {
    for (final p in particles) {
      final image = images.images[sprites[p.sprite % sprites.length]];
      if (image == null) continue;
      final at = particleAt(p, orientation.size, still ? 0 : t);
      final aspect = image.height / image.width;
      final w = aspect > 1 ? p.size / aspect : p.size;
      final h = aspect > 1 ? p.size : p.size * aspect;
      canvas.save();
      canvas.translate(at.center.dx, at.center.dy);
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

/// Die geladenen Bilder einer Szene für eine Darstellung und Ausrichtung. [dispose] gibt sie frei.
class SeasonSceneImages {
  final SeasonScene scene;
  final SceneOrientation orientation;
  final bool dark;
  final ui.Image? background;

  /// Alle Bilder nach Dateinamen (relativ zum Ordner der Saison).
  final Map<String, ui.Image> images;

  /// Die Teilchen, einmal mit festem Startwert verteilt.
  final List<Particle> particles;

  final void Function() _release;
  bool _disposed = false;

  SeasonSceneImages._({
    required this.scene,
    required this.orientation,
    required this.dark,
    required this.background,
    required this.images,
    required this.particles,
    required void Function() release,
  }) : _release = release;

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
  return SeasonSceneImages._(
    scene: scene,
    orientation: orientation,
    dark: dark,
    background: backgroundName == null ? null : loaded[backgroundName],
    images: loaded,
    particles: particles == null
        ? const []
        : seedParticles(particles, orientation.size),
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
  int refs = 0;

  _CacheEntry(this.image);
}

/// Für Tests: wie viele Bilder gerade im Speicher liegen.
@visibleForTesting
int debugSeasonImageCount(AssetBundle bundle) =>
    _SceneImageCache._byBundle[bundle]?.length ?? 0;
