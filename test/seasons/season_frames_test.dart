import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_scene.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:flutter_test/flutter_test.dart';

import 'disk_asset_bundle.dart';

/// Vorschau der animierten Szenen als Einzelbilder, nur auf Wunsch:
///
/// ```sh
/// fvm flutter test --no-pub test/seasons/season_frames_test.dart \
///   --dart-define=SEASON_FRAMES=christmas   # oder all, oder christmas,easter
/// ```
///
/// Schreibt je Saison, Modus und Ausrichtung einen Ordner unter `build/season_frames/` mit `f_0000.png` …
/// (Zeit = Nummer / FPS). Weitere Schalter: `SEASON_FRAMES_FPS` (10), `SEASON_FRAMES_SECONDS` (30),
/// `SEASON_FRAMES_SCALE` (Pixel je logischem Pixel, 1), `SEASON_FRAMES_OUT` (Zielordner) und `SEASON_FRAMES_SOURCE`
/// (ein Ordner mit scene.json statt `assets/seasons/<saison>/`, etwa `test/seasons/fixture/`).
///
/// `SEASON_FRAMES_SIZE=1000x1450` zeichnet auf eine Fläche dieser Größe (logische Pixel) wie im Chat: Die Ausrichtung
/// folgt aus der Breite ([sceneLandscapeFor]), der Ordner trägt die Größe im Namen. Ohne den Schalter je Ausrichtung
/// genau in Szenengröße.
const _seasons = String.fromEnvironment('SEASON_FRAMES');
const _fps = int.fromEnvironment('SEASON_FRAMES_FPS', defaultValue: 10);
const _seconds = int.fromEnvironment('SEASON_FRAMES_SECONDS', defaultValue: 30);
const _scale = String.fromEnvironment('SEASON_FRAMES_SCALE', defaultValue: '1');
const _out = String.fromEnvironment(
  'SEASON_FRAMES_OUT',
  defaultValue: 'build/season_frames',
);
const _source = String.fromEnvironment('SEASON_FRAMES_SOURCE');
const _size = String.fromEnvironment('SEASON_FRAMES_SIZE');

/// `1000x1450` → Size(1000, 1450); leer → null.
ui.Size? _parseSize(String value) {
  if (value.isEmpty) return null;
  final parts = value.toLowerCase().split('x');
  if (parts.length != 2) {
    throw FormatException('SEASON_FRAMES_SIZE wie 1000x1450, nicht $value');
  }
  return ui.Size(double.parse(parts[0]), double.parse(parts[1]));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final byName = Season.values.asNameMap();
  final seasons = _seasons == 'all'
      ? Season.values
      : [for (final name in _seasons.split(',')) ?byName[name.trim()]];

  test(
    'Vorschau-Bilder der Saison-Szenen',
    () async {
      final scale = double.parse(_scale);
      final box = _parseSize(_size);
      for (final season in seasons) {
        final bundle = DiskAssetBundle({
          if (_source.isNotEmpty)
            seasonDir(season): _source.endsWith('/') ? _source : '$_source/',
        });
        for (final dark in [false, true]) {
          for (final landscape
              in box == null ? [false, true] : [sceneLandscapeFor(box)]) {
            final images = await loadSeasonScene(
              bundle,
              season,
              dark: dark,
              landscape: landscape,
            );
            final name =
                '${season.name}_${dark ? 'dark' : 'light'}_'
                '${landscape ? 'landscape' : 'portrait'}'
                '${box == null ? '' : '_${box.width.round()}x${box.height.round()}'}';
            expect(images, isNotNull, reason: 'Szene $name lädt nicht');
            final loaded = images!;
            final size = box ?? loaded.orientation.size;
            final dir = Directory('$_out/$name')..createSync(recursive: true);
            for (var i = 0; i <= _seconds * _fps; i++) {
              final recorder = ui.PictureRecorder();
              final canvas = ui.Canvas(recorder)..scale(scale);
              paintSeasonScene(canvas, size, loaded, i / _fps);
              final picture = recorder.endRecording();
              final image = await picture.toImage(
                (size.width * scale).round(),
                (size.height * scale).round(),
              );
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File(
                '${dir.path}/f_${i.toString().padLeft(4, '0')}.png',
              ).writeAsBytesSync(png!.buffer.asUint8List());
              image.dispose();
              picture.dispose();
            }
            loaded.dispose();
          }
        }
      }
    },
    timeout: Timeout.none,
    skip: seasons.isEmpty
        ? 'Nur auf Wunsch: --dart-define=SEASON_FRAMES=<saison>|all'
        : false,
  );
}
