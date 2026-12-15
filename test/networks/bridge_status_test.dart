import 'package:fluffychat/networks/bridge_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
      expect(describeBridgeState(notice.state).health, BridgeHealth.error);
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
    expect(back.logins.single.summary, 'A (a) – verbunden');
  });
}
