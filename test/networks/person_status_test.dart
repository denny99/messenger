import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/networks/person_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

CachedPresence _p(String user, String presence, {String? msg, DateTime? at}) =>
    CachedPresence.fromJson({
      'user_id': user,
      'presence': presence,
      'status_msg': ?msg,
      if (at != null) 'last_active_timestamp': at.millisecondsSinceEpoch,
    });

void main() {
  final l10n = L10nDe();
  final now = DateTime(2026, 12, 14, 21, 50);

  test('WhatsApp zuletzt online aus der Statusnachricht', () {
    final seen = DateTime(2026, 12, 14, 21, 10);
    expect(
      personStatusText(
        l10n: l10n,
        presences: [
          _p(
            '@whatsapp_4915:x',
            'offline',
            msg: 'last_seen:${seen.millisecondsSinceEpoch ~/ 1000}',
            at: now,
          ),
        ],
        games: const [],
        now: now,
      ),
      'zuletzt online vor 40 Min.',
    );
  });

  test('online schlägt zuletzt online, Spiel schlägt beides', () {
    final online = _p('@whatsapp_1:x', 'online', at: now);
    expect(
      personStatusText(
        l10n: l10n,
        presences: [online],
        games: const [''],
        now: now,
      ),
      'online',
    );
    expect(
      personStatusText(
        l10n: l10n,
        presences: [online],
        games: const ['Dota 2'],
        now: now,
      ),
      '🎮 Dota 2',
    );
  });

  test('Ghosts anderer Bridges zählen nicht als zuletzt online', () {
    expect(
      personStatusText(
        l10n: l10n,
        presences: [
          _p('@discord_1:x', 'offline', at: now),
          // Telegram ohne last_seen: Der Kontakt verbirgt „zuletzt online“.
          _p('@telegram_1:x', 'offline', at: now),
        ],
        games: const [],
        now: now,
      ),
      isNull,
    );
  });

  test('Datumsformat', () {
    expect(
      formatLastSeen(l10n, DateTime(2026, 12, 13, 8, 5), now),
      'gestern 08:05',
    );
    expect(
      formatLastSeen(l10n, DateTime(2026, 12, 1, 8, 5), now),
      '01.12. 08:05',
    );
  });
}
