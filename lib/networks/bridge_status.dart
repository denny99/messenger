import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/networks/networks_page.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Debug-Bereich „Bridge-Zustand“ unter Netze verbinden: angemeldet ja/nein,
/// welches Konto, verbunden/getrennt/Fehler und wann zuletzt geprüft.
///
/// Zwei Quellen:
/// * **Ohne Befehl:** bridgev2-Bridges schreiben bei Fehlern (abgemeldet,
///   Anmeldung abgelaufen, unbekannter Fehler, länger getrennt) und bei der
///   Erholung danach eine Meldung in den Bot-Chat, mit dem Zustand als JSON im
///   Feld `fi.mau.bridge_state` (`bridge.bridge_status_notices: errors`, der
///   Standard). Die App liest nur, was schon in ihrer Datenbank liegt.
/// * **Auf Tipp:** „Zustand prüfen“ schickt je Bridge genau einen Befehl an
///   ihren Bot (`list-logins`, alte Bridges `ping`). Nie automatisch, nie
///   periodisch (am 15.12.2026 kamen sonst Dutzende Mitteilungen von Steam).
///   Das Ergebnis bleibt mit Zeitstempel auf dem Gerät gespeichert.

/// Eine Bridge, wie sie der Bereich zeigt.
class BridgeSpec {
  final String label;
  final String asset;
  final String botLocalpart;

  /// Der eine Befehl, den „Zustand prüfen“ schickt.
  final String command;

  const BridgeSpec(this.label, this.asset, this.botLocalpart, this.command);

  bool get isLegacy => command == 'ping';
}

/// Alle Bridges, die der Bereich kennt. Eine neue Bridge (etwa TeamSpeak)
/// braucht hier nur eine Zeile; ohne Bot auf dem Server zeigt der Bereich
/// „nicht eingerichtet“ und schickt nichts.
const bridgeSpecs = [
  BridgeSpec('WhatsApp', 'whatsapp', 'whatsappbot', 'list-logins'),
  BridgeSpec('Signal', 'signal', 'signalbot', 'list-logins'),
  BridgeSpec('Telegram', 'telegram', 'telegrambot', 'list-logins'),
  BridgeSpec('Steam', 'steam', 'steambot', 'list-logins'),
  BridgeSpec('E-Mail', 'email', 'emailbot', 'list-logins'),
  BridgeSpec('Zuhause', 'zuhause', 'zuhausebot', 'list-logins'),
  BridgeSpec('TeamSpeak', 'teamspeak', 'teamspeakbot', 'list-logins'),
  // Discord (v0.7) und Google Chat (Python) sind keine bridgev2-Bridges:
  // kein list-logins, keine Zustandsmeldungen im Bot-Chat.
  BridgeSpec('Discord', 'discord', 'discordbot', 'ping'),
  BridgeSpec('Google Chat', 'googlechat', 'googlechatbot', 'ping'),
];

/// Wie gut es einer Bridge geht, für Symbol und Farbe.
enum BridgeHealth { ok, pending, warning, error, unknown }

/// Deutscher Text und Gesundheit zu einem bridgev2-Zustand
/// (`status.BridgeStateEvent`).
({String text, BridgeHealth health}) describeBridgeState(
  String state,
) => switch (state) {
  'CONNECTED' => (text: 'verbunden', health: BridgeHealth.ok),
  'RUNNING' => (text: 'läuft', health: BridgeHealth.ok),
  'CONNECTING' ||
  'STARTING' ||
  'BACKFILLING' => (text: 'verbindet', health: BridgeHealth.pending),
  'TRANSIENT_DISCONNECT' => (text: 'getrennt', health: BridgeHealth.warning),
  'BAD_CREDENTIALS' => (
    text: 'Anmeldung abgelaufen',
    health: BridgeHealth.error,
  ),
  'LOGGED_OUT' => (text: 'abgemeldet', health: BridgeHealth.error),
  'UNKNOWN_ERROR' => (text: 'Fehler', health: BridgeHealth.error),
  'BRIDGE_UNREACHABLE' => (
    text: 'nicht erreichbar',
    health: BridgeHealth.error,
  ),
  'UNCONFIGURED' => (text: 'nicht eingerichtet', health: BridgeHealth.error),
  _ => (text: state, health: BridgeHealth.unknown),
};

/// Ein Konto in einer Bridge, aus der Antwort auf `list-logins` oder `ping`.
class BridgeLogin {
  final String id;
  final String name;

  /// bridgev2-Zustand (`CONNECTED` …), leer, wenn die Bridge keinen nennt.
  final String state;

  const BridgeLogin({required this.id, required this.name, this.state = ''});

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'state': state};

  factory BridgeLogin.fromJson(Map<String, Object?> json) => BridgeLogin(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    state: json['state'] as String? ?? '',
  );

  /// „Denny (+49…) – verbunden“
  String get summary {
    final who = name.isEmpty || name == id ? id : '$name ($id)';
    if (state.isEmpty) return who;
    return '$who – ${describeBridgeState(state).text}';
  }
}

/// Ergebnis einer Prüfung auf Tipp.
class BridgeCheck {
  final DateTime checkedAt;
  final List<BridgeLogin> logins;

  /// Die Bridge hat geantwortet, dass niemand angemeldet ist.
  final bool notLoggedIn;

  /// Keine Antwort, kein Bot, Befehl gescheitert …
  final String? error;

  /// Antwort, die der Parser nicht verstand (gekürzt), zur Fehlersuche.
  final String? raw;

  const BridgeCheck({
    required this.checkedAt,
    this.logins = const [],
    this.notLoggedIn = false,
    this.error,
    this.raw,
  });

  BridgeHealth get health {
    if (error != null) return BridgeHealth.error;
    if (notLoggedIn) return BridgeHealth.warning;
    if (logins.isEmpty) return BridgeHealth.unknown;
    var worst = BridgeHealth.ok;
    for (final login in logins) {
      final h = login.state.isEmpty
          ? BridgeHealth.ok
          : describeBridgeState(login.state).health;
      if (h.index > worst.index) worst = h;
    }
    return worst;
  }

  Map<String, Object?> toJson() => {
    'checkedAt': checkedAt.millisecondsSinceEpoch,
    'logins': logins.map((l) => l.toJson()).toList(),
    'notLoggedIn': notLoggedIn,
    'error': error,
    'raw': raw,
  };

  factory BridgeCheck.fromJson(Map<String, Object?> json) => BridgeCheck(
    checkedAt: DateTime.fromMillisecondsSinceEpoch(
      json['checkedAt'] as int? ?? 0,
    ),
    logins: [
      for (final l in (json['logins'] as List?) ?? const [])
        if (l is Map) BridgeLogin.fromJson(l.cast<String, Object?>()),
    ],
    notLoggedIn: json['notLoggedIn'] == true,
    error: json['error'] as String?,
    raw: json['raw'] as String?,
  );
}

// `* `id` (Name) - `CONNECTED`` (mautrix-go, `GetFormattedUserLogins`); als
// Text wandelt die Bridge das HTML zurück in Markdown, daher auch `-` als
// Aufzählung und `\_` im Zustand.
final _loginLine = RegExp(
  r'^\s*[*\-•]\s+`?([^`\s]+)`?\s+\((.*)\)\s+[-–]\s+`?([A-Z\\_]+)`?\s*$',
);
final _markdownEscape = RegExp(r'\\([\\`*_{}\[\]()#+\-.!<>])');

String _unescape(String s) =>
    s.replaceAllMapped(_markdownEscape, (m) => m.group(1)!);

String _shorten(String s) {
  final line = s.trim().split('\n').first.trim();
  return line.length > 200 ? '${line.substring(0, 200)}…' : line;
}

/// Liest die Antwort einer bridgev2-Bridge auf `list-logins`.
/// [reply] ist Text und HTML, durch einen Zeilenumbruch getrennt (wie
/// `bridgeCommandReply` sie liefert); gelesen wird nur der Text.
BridgeCheck parseListLoginsReply(String reply, DateTime at) {
  final logins = <String, BridgeLogin>{};
  for (final line in reply.split('\n')) {
    final m = _loginLine.firstMatch(line);
    if (m == null) continue;
    final id = _unescape(m.group(1)!);
    logins.putIfAbsent(
      id,
      () => BridgeLogin(
        id: id,
        name: _unescape(m.group(2)!.trim()),
        state: m.group(3)!.replaceAll(r'\', ''),
      ),
    );
  }
  if (logins.isNotEmpty) {
    return BridgeCheck(checkedAt: at, logins: logins.values.toList());
  }
  if (_notLoggedIn.hasMatch(reply)) {
    return BridgeCheck(checkedAt: at, notLoggedIn: true);
  }
  return BridgeCheck(checkedAt: at, raw: _shorten(reply));
}

final _notLoggedIn = RegExp(r"(not|n't) logged in", caseSensitive: false);
final _loggedInAs = RegExp(
  r'logged in as\s+(.+?)\s*(?:,\s*but\b|\.\s|\.$|$)',
  caseSensitive: false,
  multiLine: true,
);
final _notConnected = RegExp(
  r'not connected|disconnected',
  caseSensitive: false,
);

/// Liest die Antwort einer alten mautrix-Bridge (Discord, Google Chat) auf
/// `ping`: „You're logged in as …“ oder „You're not logged in“.
BridgeCheck parsePingReply(String reply, DateTime at) {
  final text = reply.split('\n').first;
  if (_notLoggedIn.hasMatch(text)) {
    return BridgeCheck(checkedAt: at, notLoggedIn: true);
  }
  final m = _loggedInAs.firstMatch(text);
  if (m != null) {
    final who = _unescape(m.group(1)!).replaceAll(RegExp(r'[*`]'), '').trim();
    return BridgeCheck(
      checkedAt: at,
      logins: [
        BridgeLogin(
          id: who,
          name: who,
          state: _notConnected.hasMatch(text) ? 'TRANSIENT_DISCONNECT' : '',
        ),
      ],
    );
  }
  return BridgeCheck(checkedAt: at, raw: _shorten(reply));
}

/// Eine Zustandsmeldung, die die Bridge von sich aus in den Bot-Chat
/// geschrieben hat.
class BridgeNotice {
  final String state;
  final DateTime at;
  final String? error;
  final String? message;

  /// Konto, um das es geht (Name, Telefon oder Adresse, sonst die ID).
  final String? account;

  const BridgeNotice({
    required this.state,
    required this.at,
    this.error,
    this.message,
    this.account,
  });
}

final _noticeBody = RegExp(
  r'^State update for (.+?): `([A-Z_]+)`(?: \(`([^`]*)`\))?(?:.*?: (.*))?$',
  dotAll: true,
);

/// Liest eine Zustandsmeldung aus dem Inhalt einer Bot-Nachricht; null,
/// wenn sie keine ist. Bevorzugt das JSON in `fi.mau.bridge_state`, sonst
/// den Text „State update for …: `STATE`“.
BridgeNotice? parseBridgeStateNotice(
  Map<String, Object?> content,
  DateTime sentAt,
) {
  final state = content['fi.mau.bridge_state'];
  if (state is Map) {
    final event = state['state_event'];
    if (event is! String || event.isEmpty) return null;
    final ts = state['timestamp'];
    final profile = state['remote_profile'];
    String? fromProfile(String key) {
      if (profile is! Map) return null;
      final v = profile[key];
      return v is String && v.isNotEmpty ? v : null;
    }

    String? nonEmpty(Object? v) => v is String && v.isNotEmpty ? v : null;
    return BridgeNotice(
      state: event,
      at: ts is num
          ? DateTime.fromMillisecondsSinceEpoch((ts * 1000).round())
          : sentAt,
      error: nonEmpty(state['error']),
      message: nonEmpty(state['message']),
      account:
          nonEmpty(state['remote_name']) ??
          fromProfile('name') ??
          fromProfile('phone') ??
          fromProfile('email') ??
          fromProfile('username') ??
          nonEmpty(state['remote_id']),
    );
  }
  final body = content['body'];
  if (body is! String) return null;
  final m = _noticeBody.firstMatch(body.trim());
  if (m == null) return null;
  return BridgeNotice(
    state: m.group(2)!,
    at: sentAt,
    error: m.group(3),
    message: m.group(4)?.trim(),
    account: m.group(1)!.replaceAll('`', ''),
  );
}

/// Räume, in denen der Bot sitzt und außer ihm höchstens einer: die Bot-Chats.
List<Room> _botChats(Client client, String botId) => client.rooms
    .where(
      (r) =>
          r.membership == Membership.join &&
          !r.isSpace &&
          (r.summary.mJoinedMemberCount ?? 0) <= 2 &&
          r.getState(EventTypes.RoomMember, botId)?.content['membership'] ==
              'join',
    )
    .toList();

/// Die neueste Zustandsmeldung des Bots, nur aus der lokalen Datenbank (kein
/// Befehl, keine Anfrage an den Server).
Future<BridgeNotice?> latestBridgeNotice(Client client, String botId) async {
  BridgeNotice? latest;
  for (final room in _botChats(client, botId)) {
    final List<Event> events;
    try {
      events = await client.database.getEventList(room, limit: 300);
    } catch (e) {
      Logs().w('Bot-Chat $botId nicht gelesen', e);
      continue;
    }
    for (var event in events) {
      if (event.senderId != botId) continue;
      if (event.type == EventTypes.Encrypted) {
        try {
          event = await client.encryption?.decryptRoomEvent(event) ?? event;
        } catch (_) {}
      }
      if (event.type != EventTypes.Message) continue;
      final notice = parseBridgeStateNotice(
        event.content,
        event.originServerTs,
      );
      if (notice != null && (latest == null || notice.at.isAfter(latest.at))) {
        latest = notice;
      }
    }
  }
  return latest;
}

const _storeKey = 'messenger.bridge_status';

/// Prüft eine Bridge mit genau einem Befehl an ihren Bot. Ohne Bot auf dem
/// Server oder ohne Chat mit ihm schickt sie nichts.
Future<BridgeCheck> checkBridge(Client client, BridgeSpec spec) async {
  final now = DateTime.now();
  final botId = '@${spec.botLocalpart}:${client.userID!.domain}';
  if (!await bridgeBotExists(client, botId)) {
    return BridgeCheck(
      checkedAt: now,
      error: 'auf dem Server nicht eingerichtet',
    );
  }
  // Ohne Bot-Chat war hier nie jemand angemeldet; dafür keinen Chat anlegen.
  if (_botChats(client, botId).isEmpty) {
    return BridgeCheck(checkedAt: now, notLoggedIn: true);
  }
  try {
    final reply = await bridgeCommandReply(
      client,
      spec.botLocalpart,
      spec.command,
      timeout: const Duration(seconds: 20),
    );
    final at = DateTime.now();
    return spec.isLegacy
        ? parsePingReply(reply, at)
        : parseListLoginsReply(reply, at);
  } catch (e) {
    Logs().w('Zustand von ${spec.label} nicht geprüft', e);
    return BridgeCheck(
      checkedAt: DateTime.now(),
      error: e is TimeoutException ? 'keine Antwort vom Bot' : '$e',
    );
  }
}

String _when(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final time = '${two(t.hour)}:${two(t.minute)}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) {
    return 'heute $time';
  }
  final year = t.year == now.year ? '' : '${t.year}';
  return '${two(t.day)}.${two(t.month)}.$year $time';
}

/// Der aufklappbare Bereich am Ende von Netze verbinden.
class BridgeStatusSection extends StatefulWidget {
  const BridgeStatusSection({super.key});

  @override
  State<BridgeStatusSection> createState() => _BridgeStatusSectionState();
}

class _BridgeStatusSectionState extends State<BridgeStatusSection> {
  Map<String, BridgeCheck> _checks = {};
  final Map<String, BridgeNotice?> _notices = {};
  bool _loaded = false;
  String? _checking;

  Client get _client => Matrix.of(context).client;

  bool _cacheRead = false;

  /// Gespeicherte Prüfungen, gleich beim Öffnen der Seite (nur lokal).
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cacheRead) return;
    _cacheRead = true;
    final raw = Matrix.of(context).store.getString(_storeKey);
    if (raw != null) {
      try {
        final json = (jsonDecode(raw) as Map).cast<String, Object?>();
        _checks = {
          for (final e in json.entries)
            if (e.value is Map)
              e.key: BridgeCheck.fromJson(
                (e.value as Map).cast<String, Object?>(),
              ),
        };
      } catch (e) {
        Logs().w('Gespeicherter Bridge-Zustand unlesbar', e);
      }
    }
  }

  /// Beim Aufklappen: Zustandsmeldungen der Bridges aus der lokalen
  /// Datenbank. Schickt nichts.
  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    final client = _client;
    for (final spec in bridgeSpecs) {
      if (spec.isLegacy) continue;
      final botId = '@${spec.botLocalpart}:${client.userID!.domain}';
      _notices[spec.botLocalpart] = await latestBridgeNotice(client, botId);
    }
    if (mounted) setState(() {});
  }

  /// Nur auf Tipp: je Bridge ein Befehl, nacheinander.
  Future<void> _checkAll() async {
    if (_checking != null) return;
    final client = _client;
    final store = Matrix.of(context).store;
    for (final spec in bridgeSpecs) {
      if (!mounted) return;
      setState(() => _checking = spec.label);
      _checks[spec.botLocalpart] = await checkBridge(client, spec);
      await store.setString(
        _storeKey,
        jsonEncode({for (final e in _checks.entries) e.key: e.value.toJson()}),
      );
    }
    // Neue Zustandsmeldungen, die während der Prüfung kamen, mitnehmen.
    _loaded = false;
    await _load();
    if (mounted) setState(() => _checking = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checked = _checks.values
        .map((c) => c.checkedAt)
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    return ExpansionTile(
      leading: const Icon(Icons.bug_report_outlined),
      title: const Text('Bridge-Zustand (Debug)'),
      subtitle: Text(
        checked == null
            ? 'Noch nicht geprüft'
            : 'Zuletzt geprüft: ${_when(checked)}',
      ),
      onExpansionChanged: (open) {
        if (open) _load();
      },
      children: [
        for (final spec in bridgeSpecs) _bridgeTile(theme, spec),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            '„Zustand prüfen“ schickt jeder Bridge genau einen Befehl '
            '(list-logins, bei Discord und Google Chat ping). Der Bot-Chat ist '
            'dabei stumm. Die Meldungen darunter schreiben die Bridges von '
            'sich aus bei Fehlern; die App liest sie nur.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: _checking == null ? _checkAll : null,
              icon: _checking == null
                  ? const Icon(Icons.refresh_outlined)
                  : const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
              label: Text(
                _checking == null ? 'Zustand prüfen' : 'Prüfe $_checking …',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bridgeTile(ThemeData theme, BridgeSpec spec) {
    final check = _checks[spec.botLocalpart];
    final notice = _notices[spec.botLocalpart];
    final lines = <String>[];
    if (check == null) {
      lines.add('Noch nicht geprüft');
    } else {
      final when = _when(check.checkedAt);
      if (check.error != null) {
        lines.add('$when: ${check.error}');
      } else if (check.notLoggedIn) {
        lines.add('$when: nicht angemeldet');
      } else if (check.logins.isNotEmpty) {
        lines.add('$when: angemeldet');
        lines.addAll(check.logins.map((l) => '• ${l.summary}'));
      } else {
        lines.add('$when: Antwort nicht verstanden: ${check.raw ?? ''}');
      }
    }
    if (!spec.isLegacy && _loaded) {
      if (notice == null) {
        lines.add('Keine Fehlermeldung der Bridge im Bot-Chat');
      } else {
        final state = describeBridgeState(notice.state).text;
        final detail = [?notice.error, ?notice.message].join(': ');
        lines.add(
          'Letzte Meldung ${_when(notice.at)}: '
          '${notice.account == null ? '' : '${notice.account} '}$state'
          '${detail.isEmpty ? '' : ' ($detail)'}',
        );
      }
    }
    // Eine Meldung, die neuer ist als die letzte Prüfung, zählt mehr.
    final health =
        notice != null && (check == null || notice.at.isAfter(check.checkedAt))
        ? describeBridgeState(notice.state).health
        : check?.health ?? BridgeHealth.unknown;
    final (icon, color) = switch (health) {
      BridgeHealth.ok => (Icons.check_circle_outline, Colors.green),
      BridgeHealth.pending => (Icons.sync_outlined, theme.colorScheme.primary),
      BridgeHealth.warning => (Icons.warning_amber_outlined, Colors.orange),
      BridgeHealth.error => (Icons.error_outline, theme.colorScheme.error),
      BridgeHealth.unknown => (
        Icons.help_outline,
        theme.colorScheme.onSurfaceVariant,
      ),
    };
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 14,
        backgroundImage: AssetImage('assets/networks/${spec.asset}.png'),
      ),
      title: Text(spec.label),
      subtitle: Text(lines.join('\n')),
      trailing: Icon(icon, color: color),
      isThreeLine: lines.length > 1,
    );
  }
}
