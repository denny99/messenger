import 'dart:async';

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/networks/bridge_status.dart';
import 'package:fluffychat/networks/networks_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = L10nDe();
  final at = DateTime(2026, 12, 15, 14);

  group('list-logins', () {
    test('ein Konto, Text und HTML', () {
      // Wie bridgeCommandReply: Text, Zeilenumbruch, HTML. Die erste leere
      // Zeile kommt aus GetFormattedUserLogins (make + append).
      const reply =
          '\n* `4915112345678` (+49 151 12345678) - `CONNECTED`\n'
          '<ul>\n<li><code>4915112345678</code> (+49 151 12345678) - '
          '<code>CONNECTED</code></li>\n</ul>';
      final check = parseListLoginsReply(reply, at);
      expect(check.logins, hasLength(1));
      expect(check.logins.single.id, '4915112345678');
      expect(check.logins.single.name, '+49 151 12345678');
      expect(check.logins.single.state, 'CONNECTED');
      expect(check.health, BridgeHealth.ok);
      expect(check.notLoggedIn, isFalse);
    });

    test('mehrere Postfächer, Klammern im Namen, maskierter Zustand', () {
      const reply =
          '- `denny.preis@family-price.de` (Denny (privat)) - `CONNECTED`\n'
          '- `elena\\_preis@family-price.de` (Elena) - '
          '`TRANSIENT_DISCONNECT`\n'
          '- denny@example.com (Arbeit) - BAD\\_CREDENTIALS\n'
          '<ul><li>…</li></ul>';
      final check = parseListLoginsReply(reply, at);
      expect(check.logins.map((l) => l.id), [
        'denny.preis@family-price.de',
        'elena_preis@family-price.de',
        'denny@example.com',
      ]);
      expect(check.logins.first.name, 'Denny (privat)');
      expect(check.logins.last.state, 'BAD_CREDENTIALS');
      expect(check.health, BridgeHealth.error);
    });

    test('nicht angemeldet', () {
      final check = parseListLoginsReply(
        "You're not logged in\nYou're not logged in",
        at,
      );
      expect(check.notLoggedIn, isTrue);
      expect(check.logins, isEmpty);
      expect(check.health, BridgeHealth.warning);
    });

    test('unbekannte Antwort bleibt als Rohtext', () {
      final check = parseListLoginsReply(
        'Unknown command, use the `help` command for help.\n<p>…</p>',
        at,
      );
      expect(check.logins, isEmpty);
      expect(check.notLoggedIn, isFalse);
      expect(check.raw, startsWith('Unknown command'));
      expect(check.health, BridgeHealth.unknown);
    });
  });

  group('ping (alte Bridges)', () {
    test('angemeldet', () {
      final check = parsePingReply(
        "You're logged in as **denny99** (`1234`)\n<p>…</p>",
        at,
      );
      expect(check.logins.single.name, 'denny99 (1234)');
      expect(check.logins.single.state, '');
      expect(check.health, BridgeHealth.ok);
    });

    test('angemeldet, aber getrennt', () {
      final check = parsePingReply(
        "You're logged in as Denny, but not connected.",
        at,
      );
      expect(check.logins.single.name, 'Denny');
      expect(check.logins.single.state, 'TRANSIENT_DISCONNECT');
      expect(check.health, BridgeHealth.warning);
    });

    test('nicht angemeldet', () {
      expect(parsePingReply("You're not logged in.", at).notLoggedIn, isTrue);
    });
  });

  // Je Bridge die echte Antwort, aus dem Quelltext der laufenden Version
  // (Stand 15.12.2026): bridgev2 v0.24.2 `fnListLogins` /
  // `GetFormattedUserLogins` (Zuhause, TeamSpeak, WhatsApp …), Discord
  // v0.7.7 `fnPing`, mautrix-googlechat `ping` und mautrix-python
  // `get_permission_error`.
  group('echte Antworten je Bridge', () {
    test('Zuhause (bridgev2 v0.24.2): ein Konto', () {
      // make([]string, len) + append: führende Leerzeile.
      const reply =
          '\n* `denny` (Home) - `CONNECTED`\n'
          '<ul>\n<li><code>denny</code> (Home) - <code>CONNECTED</code></li>'
          '\n</ul>';
      final check = parseListLoginsReply(reply, at);
      expect(check.notLoggedIn, isFalse);
      expect(check.logins.single.id, 'denny');
      expect(check.logins.single.name, 'Home');
      expect(check.health, BridgeHealth.ok);
    });

    test('TeamSpeak (bridgev2 v0.24.2): nicht angemeldet', () {
      final check = parseListLoginsReply(
        "You're not logged in\n<p>You're not logged in</p>",
        at,
      );
      expect(check.notLoggedIn, isTrue);
    });

    test('Discord v0.7.7: angemeldet', () {
      final check = parsePingReply(
        "You're logged in as @denny99 (`123456789012345678`)\n"
        "<p>You're logged in as @denny99 (<code>123456789012345678</code>)"
        '</p>',
        at,
      );
      expect(check.notLoggedIn, isFalse);
      expect(check.logins.single.name, '@denny99 (123456789012345678)');
      expect(check.health, BridgeHealth.ok);
    });

    test('Discord v0.7.7: Verbindung tot', () {
      final check = parsePingReply(
        "You're logged in, but the Discord connection seems to be dead 💥",
        at,
      );
      expect(check.notLoggedIn, isFalse);
      expect(check.logins.single.state, 'TRANSIENT_DISCONNECT');
      expect(check.logins.single.summary(l10n), 'Konto – getrennt');
      expect(check.health, BridgeHealth.warning);
    });

    test('Discord v0.7.7: Token ohne Verbindung', () {
      final check = parsePingReply(
        'You have a Discord token stored, but are not connected for some '
        'reason 🤔',
        at,
      );
      expect(check.notLoggedIn, isFalse);
      expect(check.health, BridgeHealth.warning);
    });

    test('Discord v0.7.7: nicht angemeldet', () {
      expect(parsePingReply("You're not logged in", at).notLoggedIn, isTrue);
    });

    test('Google Chat: angemeldet, Adresse HTML-maskiert', () {
      final check = parsePingReply(
        "You're logged in as Denny Preis &lt;denny@family-price.de&gt; "
        '(112233445566778899)\n<p>…</p>',
        at,
      );
      expect(check.notLoggedIn, isFalse);
      expect(
        check.logins.single.name,
        'Denny Preis <denny@family-price.de> (112233445566778899)',
      );
      expect(check.health, BridgeHealth.ok);
    });

    test('Google Chat: nicht angemeldet (needs_auth)', () {
      final check = parsePingReply(
        'That command requires you to be logged in.',
        at,
      );
      expect(check.notLoggedIn, isTrue);
    });

    test('Google Chat: Befehl außerhalb des Verwaltungsraums', () {
      final check = parsePingReply(
        '`ping` is a restricted command: you may only run it in management '
        'rooms.',
        at,
      );
      expect(check.notLoggedIn, isFalse);
      expect(check.failure, BridgeCheckFailure.notManagementRoom);
      expect(
        check.errorText(l10n),
        'Bot-Chat ist nicht der Verwaltungsraum der Bridge',
      );
      expect(check.health, BridgeHealth.error);
    });
  });

  group('Prüflauf', () {
    test('hängende Prüfung wird „keine Antwort vom Bot“', () async {
      final check = await checkBridgeGuarded(
        () => Completer<BridgeCheck>().future,
        timeout: const Duration(milliseconds: 10),
      );
      expect(check.errorText(l10n), 'keine Antwort vom Bot');
      expect(check.health, BridgeHealth.error);
    });

    test('Fehler wird zum Ergebnis, nicht zur Ausnahme', () async {
      final check = await checkBridgeGuarded(
        () async => throw Exception('kaputt'),
      );
      expect(check.error, contains('kaputt'));
    });

    test('ohne Bot-Chat: unbekannt, nicht „nicht angemeldet“', () {
      final check = BridgeCheck(checkedAt: at, noBotChat: true);
      expect(check.notLoggedIn, isFalse);
      expect(check.health, BridgeHealth.unknown);
      expect(BridgeCheck.fromJson(check.toJson()).noBotChat, isTrue);
    });

    test('Ergebnis vor dem letzten Lauf ist veraltet', () {
      final check = BridgeCheck(checkedAt: at, notLoggedIn: true);
      expect(isStaleCheck(check, null), isFalse);
      expect(
        isStaleCheck(check, at.subtract(const Duration(minutes: 1))),
        isFalse,
      );
      expect(isStaleCheck(check, at.add(const Duration(hours: 21))), isTrue);
    });
  });

  group('Zustandsmeldung im Bot-Chat', () {
    test('aus fi.mau.bridge_state', () {
      final notice = parseBridgeStateNotice({
        'msgtype': 'm.text',
        'body': 'State update for +49…: `BAD_CREDENTIALS` …',
        'fi.mau.bridge_state': {
          'state_event': 'BAD_CREDENTIALS',
          'timestamp': 1765800000,
          'error': 'wa-logged-out',
          'message': 'You were logged out from another device',
          'remote_id': '4915112345678',
          'remote_profile': {'phone': '+4915112345678'},
        },
      }, at);
      expect(notice, isNotNull);
      expect(notice!.state, 'BAD_CREDENTIALS');
      expect(notice.at, DateTime.fromMillisecondsSinceEpoch(1765800000 * 1000));
      expect(notice.error, 'wa-logged-out');
      expect(notice.message, 'You were logged out from another device');
      expect(notice.account, '+4915112345678');
      expect(bridgeStateHealth(notice.state), BridgeHealth.error);
    });

    test('nur Text, ohne JSON', () {
      final notice = parseBridgeStateNotice({
        'msgtype': 'm.notice',
        'body':
            'State update for Denny: `TRANSIENT_DISCONNECT` (`steam-x`) '
            'not resolved after waiting 5 minutes: Disconnected from Steam',
      }, at);
      expect(notice!.state, 'TRANSIENT_DISCONNECT');
      expect(notice.account, 'Denny');
      expect(notice.error, 'steam-x');
      expect(notice.message, 'Disconnected from Steam');
      expect(notice.at, at);
    });

    test('normale Bot-Nachricht ist keine Meldung', () {
      expect(
        parseBridgeStateNotice({'msgtype': 'm.notice', 'body': 'Hallo'}, at),
        isNull,
      );
    });
  });

  test('Prüfung übersteht Speichern und Laden', () {
    final check = parseListLoginsReply('* `a` (A) - `CONNECTED`', at);
    final back = BridgeCheck.fromJson(check.toJson());
    expect(back.checkedAt, at);
    expect(back.logins.single.summary(l10n), 'A (a) – verbunden');
  });

  test('gescheiterter Befehl nennt den Bot, auch nach dem Speichern', () {
    final check = BridgeCheck.failed(
      const BridgeBotException('@whatsappbot:family-price.de'),
    );
    expect(check.failure, BridgeCheckFailure.commandNotSent);
    expect(
      check.errorText(l10n),
      'Befehl an @whatsappbot:family-price.de nicht gesendet',
    );
    final back = BridgeCheck.fromJson(check.toJson());
    expect(back.errorText(l10n), check.errorText(l10n));
    // Alter gespeicherter Stand ohne Bot: allgemeiner Text.
    final old = BridgeCheck(
      checkedAt: at,
      failure: BridgeCheckFailure.commandNotSent,
    );
    expect(old.errorText(l10n), 'Befehl an den Bot nicht gesendet');
  });
}
