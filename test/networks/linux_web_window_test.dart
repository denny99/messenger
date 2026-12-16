import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:fluffychat/networks/linux_web_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('localDocumentNavigation', () {
    const document = 'file:///tmp/messenger-mail-x-window.html';

    LocalDocumentNavigation decide(String url) =>
        localDocumentNavigation(url, document);

    test('lädt das Dokument selbst, auch mit Sprungmarke', () {
      expect(decide(document), LocalDocumentNavigation.allow);
      expect(decide('$document#footer'), LocalDocumentNavigation.allow);
      expect(decide('about:blank'), LocalDocumentNavigation.allow);
    });

    test('gibt Links ins Netz und an andere Apps nach draußen', () {
      expect(
        decide('https://example.org/newsletter?id=1'),
        LocalDocumentNavigation.openExternally,
      );
      expect(
        decide('http://example.org/'),
        LocalDocumentNavigation.openExternally,
      );
      expect(
        decide('mailto:someone@example.org'),
        LocalDocumentNavigation.openExternally,
      );
      expect(decide('tel:+491234'), LocalDocumentNavigation.openExternally);
    });

    test('sperrt andere lokale Dateien, data:, javascript: und Unlesbares', () {
      expect(decide('file:///etc/passwd'), LocalDocumentNavigation.block);
      expect(
        decide('file:///tmp/messenger-mail-x.html'),
        LocalDocumentNavigation.block,
      );
      expect(decide('data:text/html,<p>hi</p>'), LocalDocumentNavigation.block);
      expect(decide('javascript:alert(1)'), LocalDocumentNavigation.block);
      expect(decide('blob:null/123'), LocalDocumentNavigation.block);
      expect(decide('http://[::1'), LocalDocumentNavigation.block);
    });
  });

  test('webCookiesFromWebview übernimmt Name, Wert, Domain und Pfad', () {
    final cookies = webCookiesFromWebview([
      WebviewCookie(
        name: 'SID',
        value: 'abc',
        domain: '.google.com',
        path: '/',
        expires: null,
        secure: true,
        httpOnly: true,
        sessionOnly: true,
      ),
      WebviewCookie(
        name: 'COMPASS',
        value: 'def',
        domain: 'chat.google.com',
        path: '/u/0',
        expires: DateTime(2030),
        secure: true,
        httpOnly: true,
        sessionOnly: false,
      ),
    ]);
    expect(
      [for (final c in cookies) '${c.name}=${c.value}@${c.domain}${c.path}'],
      ['SID=abc@.google.com/', 'COMPASS=def@chat.google.com/u/0'],
    );
  });
}
