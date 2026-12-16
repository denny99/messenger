import 'dart:io';

import 'package:fluffychat/utils/linux_record_support.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hasExecutables', () {
    late Directory dirA;
    late Directory dirB;

    setUp(() {
      dirA = Directory.systemTemp.createTempSync('record_a');
      dirB = Directory.systemTemp.createTempSync('record_b');
    });

    tearDown(() {
      dirA.deleteSync(recursive: true);
      dirB.deleteSync(recursive: true);
    });

    void tool(Directory dir, String name, {bool executable = true}) {
      final file = File('${dir.path}/$name')..writeAsStringSync('#!/bin/sh\n');
      if (executable) Process.runSync('chmod', ['+x', file.path]);
    }

    test('findet beide Programme in verschiedenen Ordnern', () {
      tool(dirA, 'parecord');
      tool(dirB, 'ffmpeg');
      expect(
        LinuxRecordSupport.hasExecutables(const [
          'parecord',
          'ffmpeg',
        ], path: '${dirA.path}:${dirB.path}'),
        isTrue,
      );
    });

    test('ein fehlendes Programm reicht für false', () {
      tool(dirA, 'parecord');
      expect(
        LinuxRecordSupport.hasExecutables(const [
          'parecord',
          'ffmpeg',
        ], path: dirA.path),
        isFalse,
      );
    });

    test('eine Datei ohne x-Bit und ein Ordner zählen nicht', () {
      tool(dirA, 'parecord', executable: false);
      Directory('${dirA.path}/ffmpeg').createSync();
      expect(
        LinuxRecordSupport.hasExecutables(const ['parecord'], path: dirA.path),
        isFalse,
      );
      expect(
        LinuxRecordSupport.hasExecutables(const ['ffmpeg'], path: dirA.path),
        isFalse,
      );
    });

    test('leerer PATH', () {
      expect(
        LinuxRecordSupport.hasExecutables(const ['ffmpeg'], path: ''),
        isFalse,
      );
    });
  });

  group('ffmpegListsLibopus', () {
    test('erkennt libopus in der Encoder-Liste', () {
      const out = '''
Encoders:
 V..... = Video
 ------
 A....D aac                  AAC (Advanced Audio Coding)
 A....D libopus              libopus Opus (codec opus)
''';
      expect(LinuxRecordSupport.ffmpegListsLibopus(out), isTrue);
    });

    test('nur der eingebaute opus-Encoder zählt nicht', () {
      const out = '''
 A....D aac                  AAC (Advanced Audio Coding)
 A..X.D opus                 Opus
''';
      expect(LinuxRecordSupport.ffmpegListsLibopus(out), isFalse);
    });
  });
}
