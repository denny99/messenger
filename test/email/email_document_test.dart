import 'package:fluffychat/pages/chat/events/email_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ohne Freigabe nur eingebettete Bilder, kein Skript', () {
    final doc = emailDocument(
      '<html><body><img src="https://x/p.gif"></body></html>',
      false,
    );
    expect(doc, contains("default-src 'none'"));
    expect(doc, contains('img-src data:"'));
    expect(
      doc.indexOf('Content-Security-Policy'),
      lessThan(doc.indexOf('<html>')),
    );
  });

  test('mit Freigabe Bilder aus dem Netz', () {
    final doc = emailDocument('<p>Hallo</p>', true);
    expect(doc, contains('img-src data: https: http:'));
    expect(doc, isNot(contains('script-src')));
  });

  test('Vorschau: rohes quoted-printable-HTML wird zu Text', () {
    const raw =
        '<!DOCTYPE html><html lang=3D"de"><he=\nad><meta charset=3D"UTF-8">'
        '<title>Frohe Weihnachten</title><style>body { margin:0; }</style>'
        '</head><body><table><tr><td>Frohe Weihnachten von der Seitz-M=C3=BC=\nhle'
        '</td></tr><tr><td>Liebe G=C3=A4ste,<br>wir w=C3=BCnschen&nbsp;Ihnen '
        'ein frohes Fest.</td></tr></table></body></html>';
    expect(
      emailPreviewText(raw, subject: 'Frohe Weihnachten von der Seitz-Mühle'),
      'Liebe Gäste, wir wünschen Ihnen ein frohes Fest.',
    );
  });

  test('Vorschau: höchstens 350 Zeichen, an einer Wortgrenze', () {
    final text = List.filled(100, 'Wort').join(' ');
    final preview = emailPreviewText('<p>$text</p>');
    expect(preview.length, lessThanOrEqualTo(351));
    expect(preview, endsWith('Wort…'));
  });

  test('normaler Text bleibt unverändert', () {
    expect(decodeQuotedPrintableIfNeeded('a = b'), 'a = b');
  });
}
