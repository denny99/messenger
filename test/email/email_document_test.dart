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
}
