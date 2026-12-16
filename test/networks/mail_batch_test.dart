import 'package:fluffychat/networks/mail_batch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mehrere Dateien tragen dieselbe Kennung, ihre Stelle und die Zahl', () {
    expect(mailBatchPart(id: 'b1', index: 0, count: 2), {
      'id': 'b1',
      'index': 0,
      'count': 2,
    });
    expect(mailBatchPart(id: 'b1', index: 1, count: 2), {
      'id': 'b1',
      'index': 1,
      'count': 2,
    });
  });

  test('Eine einzelne Datei bekommt keine Marke', () {
    expect(mailBatchPart(id: 'b1', index: 0, count: 1), isNull);
  });

  test('Der Text wird die Bildunterschrift, auch bei mehreren Dateien', () {
    expect(mailBatchCaption('  Hier die Bilder  '), 'Hier die Bilder');
    expect(mailBatchCaption('   '), isNull);
    expect(mailBatchCaption('/befehl'), isNull);
  });
}
