import 'dart:io';

import 'package:flutter/foundation.dart';

/// Sprachnachrichten unter Linux: `record_linux` nimmt mit `parecord`
/// (PulseAudio/PipeWire) auf und kodiert mit `ffmpeg`. Beides kommt vom
/// System, nicht aus dem Paket der App.
abstract class LinuxRecordSupport {
  /// Ob `parecord` und `ffmpeg` im PATH liegen; einmal geprüft, dann gemerkt.
  static final bool toolsAvailable = hasExecutables(const [
    'parecord',
    'ffmpeg',
  ]);

  static Future<bool>? _opus;

  /// Ob das `ffmpeg` des Systems Opus kodieren kann (`libopus`); sonst nimmt
  /// die Aufnahme AAC, das ffmpeg immer mitbringt. Einmal geprüft, dann
  /// gemerkt.
  static Future<bool> get ffmpegEncodesOpus => _opus ??= _checkLibopus();

  static Future<bool> _checkLibopus() async {
    try {
      final result = await Process.run('ffmpeg', const [
        '-hide_banner',
        '-encoders',
      ]);
      return result.exitCode == 0 &&
          ffmpegListsLibopus(result.stdout.toString());
    } catch (_) {
      return false;
    }
  }

  /// Ob die Ausgabe von `ffmpeg -encoders` den Encoder `libopus` nennt.
  @visibleForTesting
  static bool ffmpegListsLibopus(String encoders) =>
      RegExp(r'^\s*A\S*\s+libopus\s', multiLine: true).hasMatch(encoders);

  /// Ob jedes Programm aus [names] als ausführbare Datei in einem Ordner von
  /// [path] (Standard: `PATH` der Umgebung) liegt. Startet keinen Prozess.
  @visibleForTesting
  static bool hasExecutables(List<String> names, {String? path}) {
    final dirs = (path ?? Platform.environment['PATH'] ?? '')
        .split(':')
        .where((dir) => dir.isNotEmpty)
        .toList();
    return names.every(
      (name) => dirs.any((dir) {
        final stat = FileStat.statSync('$dir/$name');
        // Eines der drei x-Bits (Besitzer, Gruppe, alle) reicht.
        return stat.type == FileSystemEntityType.file && stat.mode & 0x49 != 0;
      }),
    );
  }
}
