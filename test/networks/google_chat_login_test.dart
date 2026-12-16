import 'package:fluffychat/networks/google_chat_login_page.dart';
import 'package:fluffychat/networks/web_cookies.dart';
import 'package:flutter_test/flutter_test.dart';

WebCookie _cookie(String name, String domain, {String path = '/'}) =>
    WebCookie(name: name, value: '$name-$path', domain: domain, path: path);

void main() {
  group('googleChatLoginCookies', () {
    // So nennt WebKitGTK unter Linux die Cookies für chat.google.com.
    final linux = [
      _cookie('SID', '.google.com'),
      _cookie('HSID', '.google.com'),
      _cookie('SSID', '.google.com'),
      _cookie('OSID', 'chat.google.com'),
      _cookie('COMPASS', 'chat.google.com', path: '/u/0'),
      _cookie('COMPASS', 'chat.google.com'),
      _cookie('NID', '.google.com'),
    ];

    test('nimmt die fünf Cookies, bei COMPASS den mit Pfad "/"', () {
      expect(googleChatLoginCookies(linux), {
        'compass': 'COMPASS-/',
        'ssid': 'SSID-/',
        'sid': 'SID-/',
        'osid': 'OSID-/',
        'hsid': 'HSID-/',
      });
    });

    test('null, solange einer fehlt', () {
      expect(
        googleChatLoginCookies(linux.where((c) => c.name != 'OSID').toList()),
        isNull,
      );
    });

    test('übersieht Cookies anderer Domains', () {
      final foreign = [
        for (final c in linux)
          c.name == 'SID' ? _cookie('SID', '.youtube.com') : c,
      ];
      expect(googleChatLoginCookies(foreign), isNull);
    });
  });
}
