import 'dart:convert';

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/networks/bridge_status.dart';
import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/networks/oauth_redirect_page.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Antwort von mautrix-whatsapp v0.2611 auf GET /v3/whoami (gekürzt, Nummer
// erfunden).
const _whoami = {
  'network': {'displayname': 'WhatsApp', 'network_id': 'whatsapp'},
  'login_flows': [
    {'name': 'QR', 'description': 'Scan a QR code', 'id': 'qr'},
    {'name': 'Pairing code', 'description': 'Phone number', 'id': 'phone'},
  ],
  'homeserver': 'family-price.de',
  'bridge_bot': '@whatsappbot:family-price.de',
  'command_prefix': '!wa',
  'logins': [
    {
      'state_event': 'CONNECTED',
      'state_ts': 1765800000,
      'state': {
        'state_event': 'CONNECTED',
        'timestamp': 1765800000,
        'ttl': 3600,
      },
      'id': '4915112345678',
      'name': 'Denny',
      'profile': {'phone': '+4915112345678', 'name': 'Denny'},
    },
    {
      // Ältere Bridges: Zustand nur oben.
      'state_event': 'BAD_CREDENTIALS',
      'state_reason': 'wa-logged-out',
      'id': '4917000000000',
      'name': '',
      'profile': {'phone': '+4917000000000'},
    },
  ],
};

void main() {
  final l10n = L10nDe();
  group('whoami', () {
    test('Konten, Zustände und Anmeldewege', () {
      final w = ProvisioningWhoami.fromJson(_whoami);
      expect(w.networkName, 'WhatsApp');
      expect(w.flows.map((f) => f.id), ['qr', 'phone']);
      expect(w.logins, hasLength(2));
      expect(w.logins[0].state, 'CONNECTED');
      expect(
        w.logins[0].stateAt,
        DateTime.fromMillisecondsSinceEpoch(1765800000 * 1000),
      );
      expect(w.logins[1].state, 'BAD_CREDENTIALS');
      expect(w.logins[1].error, 'wa-logged-out');
    });

    test('Übersicht: Name, Nummer, Zustand', () {
      final o = NetworkOverview.fromWhoami(
        networkSpecs.first,
        ProvisioningWhoami.fromJson(_whoami),
        DateTime(2026, 12, 15),
      );
      final first = o.accounts[0];
      expect(first.title, 'Denny');
      expect(first.detail, '+4915112345678');
      expect(first.statusText(l10n), 'verbunden');
      expect(first.health, BridgeHealth.ok);
      final second = o.accounts[1];
      expect(second.title, '+4917000000000');
      expect(second.detail, isNull);
      expect(second.statusText(l10n), 'Anmeldung abgelaufen');
      expect(second.problem, 'wa-logged-out');
      expect(o.health, BridgeHealth.error);
      expect(o.summary(l10n), '2 Konten, 1 mit Problem');
      expect(o.canConnect, isTrue);
    });

    test('ohne Konto', () {
      final o = NetworkOverview.fromWhoami(
        networkSpecs.first,
        ProvisioningWhoami.fromJson({
          'login_flows': [
            {'id': 'qr', 'name': 'QR'},
          ],
          'logins': null,
        }),
        DateTime(2026, 12, 15),
      );
      expect(o.accounts, isEmpty);
      expect(o.summary(l10n), 'Nicht verbunden');
      expect(o.health, BridgeHealth.unknown);
    });

    test('Postfach: Adresse als Titel, UUIDs nicht als Detail', () {
      final a = NetworkAccount.fromProvisioning(
        ProvisioningLogin.fromJson({
          'id': '6f1c2a3b-0000-4000-8000-000000000000',
          'name': '',
          'profile': {'email': 'denny@example.org'},
          'state': {'state_event': 'BRIDGE_UNREACHABLE', 'message': 'IMAP'},
        }),
      );
      expect(a.title, 'denny@example.org');
      expect(a.detail, isNull);
      expect(a.statusText(l10n), 'nicht erreichbar');
      expect(a.problem, 'IMAP');
    });
  });

  group('Übersicht aus dem Bot-Chat', () {
    final discord = networkSpecs.firstWhere((s) => s.label == 'Discord');

    test('ping: angemeldet', () {
      final check = parsePingReply(
        "You're logged in as denny (`123`)\n",
        DateTime(2026, 12, 15, 10),
      );
      final o = NetworkOverview.fromCheck(discord, check);
      expect(o.accounts.single.title, 'denny (123)');
      expect(o.accounts.single.statusText(l10n), 'angemeldet');
      expect(o.source, NetworkSource.botChat);
      expect(o.summary(l10n), 'Verbunden');
      expect(o.canConnect, isTrue);
    });

    test('Bridge fehlt auf dem Server', () {
      final o = NetworkOverview.fromCheck(
        discord,
        BridgeCheck(
          checkedAt: DateTime(2026, 12, 15),
          failure: BridgeCheckFailure.notConfigured,
        ),
      );
      expect(o.notConfigured, isTrue);
      expect(o.canConnect, isFalse);
      expect(o.summary(l10n), 'Auf dem Server nicht eingerichtet');
    });

    test('bridgev2 ohne erreichbare API: kein Anmelden', () {
      final o = NetworkOverview.fromCheck(
        networkSpecs.first,
        parseListLoginsReply(
          '* `4915112345678` (Denny) - `CONNECTED`\n',
          DateTime(2026, 12, 15),
        ),
        provisioningUnavailable: true,
      );
      expect(o.accounts.single.statusText(l10n), 'verbunden');
      expect(o.canConnect, isFalse);
    });

    test('logout-Antwort', () {
      expect(parseLogoutReply(l10n, 'Logged out\n<p>Logged out</p>'), isNull);
      expect(
        parseLogoutReply(l10n, 'Login `x` not found\n'),
        'Login `x` not found',
      );
    });
  });

  group('Login-Schritte', () {
    test('QR-Code', () {
      final step = BridgeLoginStep.fromJson({
        'login_id': 'abc',
        'type': 'display_and_wait',
        'step_id': 'fi.mau.whatsapp.login.qr',
        'instructions': 'Scan the QR code',
        'display_and_wait': {'type': 'qr', 'data': '2@xyz'},
      });
      expect(step.type, LoginStepType.displayAndWait);
      expect(step.displayType, LoginDisplayType.qr);
      expect(step.displayData, '2@xyz');
      expect(step.displaysUrl, isFalse);
    });

    test('Eingabefelder', () {
      final step = BridgeLoginStep.fromJson({
        'login_id': 'abc',
        'type': 'user_input',
        'step_id': 'credentials',
        'user_input': {
          'fields': [
            {'type': 'email', 'id': 'email', 'name': 'Email Address'},
            {'type': 'password', 'id': 'password', 'name': 'Password'},
            {
              'type': 'phone_number',
              'id': 'phone',
              'name': 'Phone',
              'pattern': r'^\+[0-9]+$',
            },
          ],
        },
      });
      expect(step.fields.map((f) => f.id), ['email', 'password', 'phone']);
      expect(step.fields[1].secret, isTrue);
      expect(step.fields[2].validate(l10n, '+4915112345678'), isNull);
      expect(step.fields[2].validate(l10n, '015112345678'), isNotNull);
    });

    test('Gmail: Code ist eine Adresse', () {
      final step = BridgeLoginStep.fromJson({
        'login_id': 'abc',
        'type': 'display_and_wait',
        'step_id': 'oauth_wait',
        'display_and_wait': {
          'type': 'code',
          'data': 'https://accounts.google.com/o/oauth2/auth?x=1',
        },
      });
      expect(step.displaysUrl, isTrue);
    });

    test('fertig', () {
      final step = BridgeLoginStep.fromJson({
        'login_id': 'abc',
        'type': 'complete',
        'step_id': 'complete',
        'complete': {'user_login_id': '4915112345678'},
      });
      expect(step.type, LoginStepType.complete);
      expect(step.completedLoginId, '4915112345678');
    });

    test('Anleitung ohne Markdown und Bot-Befehle', () {
      expect(
        plainInstructions(
          'Sign in as **a@b.de**.\n\n\n\nRun:\n\n    !matrimail oauth '
          'paste-code <url>\n\nThe bridge `waits`.',
        ),
        'Sign in as a@b.de.\n\nRun:\n\nThe bridge waits.',
      );
    });

    test('Loopback-Umleitung', () {
      expect(isLoopbackRedirect('http://127.0.0.1:8765/cb?code=1'), isTrue);
      expect(isLoopbackRedirect('http://localhost:1/x'), isTrue);
      expect(isLoopbackRedirect('https://accounts.google.com/'), isFalse);
    });
  });

  group('Client', () {
    test('Adresse, user_id und Token', () async {
      late http.Request seen;
      final api = BridgeProvisioning(
        homeserver: Uri.parse('https://family-price.de'),
        slug: 'whatsapp',
        userId: '@denny:family-price.de',
        accessToken: () => 'tok',
        httpClient: MockClient((r) async {
          seen = r;
          return http.Response(jsonEncode(_whoami), 200);
        }),
      );
      final w = await api.whoami();
      expect(
        seen.url.toString(),
        'https://family-price.de/_matrix/provision/whatsapp/v3/whoami'
        '?user_id=%40denny%3Afamily-price.de',
      );
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(w.logins, hasLength(2));
    });

    test(
      'Token je Anfrage frisch (Synapse erneuert ihn alle paar Minuten)',
      () async {
        final seen = <String?>[];
        var token = 'alt';
        final api = BridgeProvisioning(
          homeserver: Uri.parse('https://family-price.de'),
          slug: 'teamspeak',
          userId: '@denny:family-price.de',
          accessToken: () => token,
          httpClient: MockClient((r) async {
            seen.add(r.headers['Authorization']);
            return http.Response(jsonEncode(_whoami), 200);
          }),
        );
        await api.whoami();
        token = 'neu';
        await api.whoami();
        expect(seen, ['Bearer alt', 'Bearer neu']);
      },
    );

    test('Eingaben gehen an den richtigen Schritt', () async {
      late http.Request seen;
      final api = BridgeProvisioning(
        homeserver: Uri.parse('https://family-price.de'),
        slug: 'email',
        userId: '@denny:family-price.de',
        accessToken: () => 'tok',
        httpClient: MockClient((r) async {
          seen = r;
          return http.Response(
            jsonEncode({
              'login_id': 'L1',
              'type': 'complete',
              'step_id': 'complete',
            }),
            200,
          );
        }),
      );
      final next = await api.submitStep(
        const BridgeLoginStep(
          loginId: 'L1',
          type: LoginStepType.userInput,
          stepId: 'credentials',
        ),
        {'email': 'a@b.de', 'password': 'x'},
      );
      expect(seen.method, 'POST');
      expect(
        seen.url.path,
        '/_matrix/provision/email/v3/login/step/L1/credentials/user_input',
      );
      expect(jsonDecode(seen.body), {'email': 'a@b.de', 'password': 'x'});
      expect(next.type, LoginStepType.complete);
    });

    test('Synapse kennt den Pfad nicht: nicht erreichbar', () async {
      final api = BridgeProvisioning(
        homeserver: Uri.parse('https://family-price.de'),
        slug: 'signal',
        userId: '@denny:family-price.de',
        accessToken: () => 'tok',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'errcode': 'M_UNRECOGNIZED',
              'error': 'Unrecognized request',
            }),
            404,
          ),
        ),
      );
      await expectLater(
        api.whoami(),
        throwsA(
          isA<ProvisioningException>().having(
            (e) => e.unavailable,
            'unavailable',
            isTrue,
          ),
        ),
      );
    });

    test('Fehler der Bridge kommt als Text an', () async {
      final api = BridgeProvisioning(
        homeserver: Uri.parse('https://family-price.de'),
        slug: 'steam',
        userId: '@denny:family-price.de',
        accessToken: () => 'tok',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'errcode': 'M_FORBIDDEN', 'error': 'nope'}),
            403,
          ),
        ),
      );
      final e = await api
          .logout('x')
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect(e, isA<ProvisioningException>());
      expect((e as ProvisioningException).unavailable, isFalse);
      expect(e.message(l10n), 'Keine Berechtigung bei der Bridge');
    });
  });
}
