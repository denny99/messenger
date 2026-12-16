import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Liest Assets direkt von der Platte, mit Umleitung von Asset-Pfaden auf Ordner (z. B. die Fixture-Szene unter
/// `test/seasons/fixture/` statt `assets/seasons/christmas/`). Ohne Umleitung gilt der Pfad relativ zum Projekt.
///
/// Dateizugriffe sind echte Ein- und Ausgaben: in `testWidgets` nur innerhalb von `tester.runAsync`.
class DiskAssetBundle extends CachingAssetBundle {
  final Map<String, String> redirects;

  /// Wie oft eine Datei gelesen wurde, je Asset-Pfad.
  final loads = <String, int>{};

  DiskAssetBundle([this.redirects = const {}]);

  String _path(String key) {
    for (final entry in redirects.entries) {
      if (key.startsWith(entry.key)) {
        return entry.value + key.substring(entry.key.length);
      }
    }
    return key;
  }

  @override
  Future<ByteData> load(String key) async {
    loads[key] = (loads[key] ?? 0) + 1;
    final file = File(_path(key));
    if (!file.existsSync()) throw FlutterError('Asset fehlt: $key');
    final bytes = await file.readAsBytes();
    return ByteData.sublistView(bytes);
  }
}

/// Die Fixture-Szene als Weihnachten.
DiskAssetBundle fixtureBundle() =>
    DiskAssetBundle({'assets/seasons/christmas/': 'test/seasons/fixture/'});
