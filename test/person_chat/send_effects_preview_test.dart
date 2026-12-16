// Messenger (Effekte): Vorschaubilder der Chat-Effekte, je Effekt drei
// Zeitpunkte, hell und dunkel. Läuft nur mit Zielordner:
//   fvm flutter test --no-pub test/person_chat/send_effects_preview_test.dart \
//     --dart-define=SEND_EFFECTS_PREVIEW=/pfad/zum/ordner
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluffychat/person_chat/send_effect_overlay.dart';
import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _out = String.fromEnvironment('SEND_EFFECTS_PREVIEW');

const _frame = Size(300, 540);
const _times = [0.15, 0.4, 0.7];
const _perImage = 4;

void main() {
  test('Vorschau der Chat-Effekte', () async {
    for (final dark in [false, true]) {
      final background = dark
          ? const Color(0xFF141218) // theme-ok: Testbild
          : const Color(0xFFFBF8FD); // theme-ok: Testbild
      const effects = SendEffect.values;
      for (var page = 0; page * _perImage < effects.length; page++) {
        final chunk = effects.skip(page * _perImage).take(_perImage).toList();
        final width = _frame.width * _times.length * 2 + 30;
        final height = (_frame.height + 10) * (chunk.length / 2).ceil();
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          Rect.fromLTWH(0, 0, width, height),
          Paint()..color = Colors.black.withAlpha(255),
        );
        for (final (i, effect) in chunk.indexed) {
          for (final (j, t) in _times.indexed) {
            final left =
                (i % 2) * (_frame.width * _times.length + 30) +
                j * _frame.width;
            final top = (i ~/ 2) * (_frame.height + 10);
            canvas.save();
            canvas.translate(left, top);
            canvas.clipRect(Offset.zero & _frame);
            canvas.drawRect(Offset.zero & _frame, Paint()..color = background);
            paintSendEffect(canvas, _frame, effect, t, seed: 3, dark: dark);
            canvas.restore();
          }
        }
        final image = await recorder.endRecording().toImage(
          width.round(),
          height.round(),
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final name = '${dark ? 'dunkel' : 'hell'}_${page + 1}.png';
        File('$_out/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
    }
  }, skip: _out.isEmpty);
}
