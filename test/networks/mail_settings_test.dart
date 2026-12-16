import 'dart:convert';

import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

BridgeProvisioning _api(Future<http.Response> Function(http.Request) handler) =>
    BridgeProvisioning(
      homeserver: Uri.parse('https://family-price.de'),
      slug: 'email',
      userId: '@denny:family-price.de',
      accessToken: () => 'tok',
      httpClient: MockClient(handler),
    );

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('Papierkorb für gelesene Mails (mail_user_settings)', () {
    test('JSON lesen und schreiben', () {
      expect(
        MailUserSettings.fromJson({'trash_on_read': true}).trashOnRead,
        isTrue,
      );
      expect(
        MailUserSettings.fromJson({'trash_on_read': false}).trashOnRead,
        isFalse,
      );
      // Fehlt oder Unsinn: aus.
      expect(MailUserSettings.fromJson({}).trashOnRead, isFalse);
      expect(
        MailUserSettings.fromJson({'trash_on_read': 1}).trashOnRead,
        isFalse,
      );
      expect(const MailUserSettings(trashOnRead: true).toJson(), {
        'trash_on_read': true,
      });
    });

    test('GET und PUT', () async {
      final seen = <http.Request>[];
      final api = _api((r) async {
        seen.add(r);
        return _json({'trash_on_read': r.method == 'PUT'});
      });
      expect((await api.mailUserSettings()).trashOnRead, isFalse);
      expect(
        (await api.setMailUserSettings(trashOnRead: true)).trashOnRead,
        isTrue,
      );
      expect(seen[0].method, 'GET');
      expect(
        seen[0].url.toString(),
        'https://family-price.de/_matrix/provision/email/v3/mail_user_settings'
        '?user_id=%40denny%3Afamily-price.de',
      );
      expect(seen[1].method, 'PUT');
      expect(
        seen[1].url.path,
        '/_matrix/provision/email/v3/mail_user_settings',
      );
      expect(seen[1].headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(seen[1].body), {'trash_on_read': true});
    });

    test('Schalter nur mit Postfach und neuer Bridge', () async {
      Future<MailUserSettings?> load({
        required List<Object> logins,
        int settingsStatus = 200,
      }) => usableMailUserSettings(
        _api(
          (r) async => r.url.path.endsWith('/whoami')
              ? _json({'logins': logins})
              : settingsStatus == 200
              ? _json({'trash_on_read': true})
              : _json({
                  'errcode': 'M_UNRECOGNIZED',
                  'error': 'Unrecognized request',
                }, settingsStatus),
        ),
      );
      final mailbox = {
        'id': 'email:a@b.de',
        'profile': {'email': 'a@b.de'},
      };
      expect((await load(logins: [mailbox]))?.trashOnRead, isTrue);
      // Kein Postfach: kein Schalter.
      expect(await load(logins: []), isNull);
      // Ältere Bridge ohne den Pfad.
      expect(await load(logins: [mailbox], settingsStatus: 404), isNull);
      // Bridge nicht erreichbar.
      expect(await load(logins: [mailbox], settingsStatus: 502), isNull);
    });
  });

  group('Signatur (mail_settings)', () {
    test('JSON lesen und schreiben', () {
      expect(
        MailAccountSettings.fromJson({
          'signature': 'Viele Grüße\nDenny',
        }).signature,
        'Viele Grüße\nDenny',
      );
      expect(MailAccountSettings.fromJson({'signature': ''}).signature, '');
      expect(MailAccountSettings.fromJson({}).signature, '');
      expect(MailAccountSettings.fromJson({'signature': null}).signature, '');
      expect(const MailAccountSettings(signature: 'Gruß').toJson(), {
        'signature': 'Gruß',
      });
    });

    test('GET und PUT mit login_id', () async {
      final seen = <http.Request>[];
      final api = _api((r) async {
        seen.add(r);
        return _json({'signature': r.method == 'PUT' ? 'neu' : 'alt'});
      });
      expect((await api.mailSettings('email:a@b.de')).signature, 'alt');
      expect(
        (await api.setMailSettings('email:a@b.de', signature: 'neu')).signature,
        'neu',
      );
      for (final r in seen) {
        expect(r.url.path, '/_matrix/provision/email/v3/mail_settings');
        expect(r.url.queryParameters, {
          'user_id': '@denny:family-price.de',
          'login_id': 'email:a@b.de',
        });
      }
      expect(seen.map((r) => r.method), ['GET', 'PUT']);
      expect(jsonDecode(seen[1].body), {'signature': 'neu'});
    });

    test(
      'Ältere Bridge: Pfad unbekannt, Konto unbekannt ist etwas anderes',
      () {
        expect(
          const ProvisioningException(
            404,
            errcode: 'M_UNRECOGNIZED',
          ).unknownRoute,
          isTrue,
        );
        expect(const ProvisioningException(404).unknownRoute, isTrue);
        expect(
          const ProvisioningException(404, errcode: 'M_NOT_FOUND').unknownRoute,
          isFalse,
        );
        expect(
          const ProvisioningException(
            400,
            errcode: 'M_INVALID_PARAM',
          ).unknownRoute,
          isFalse,
        );
      },
    );
  });
}
