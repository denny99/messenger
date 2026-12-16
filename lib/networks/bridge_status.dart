import 'dart:async';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/networks_page.dart';
import 'package:matrix/matrix.dart';

/// Zustand der Bridges aus dem Bot-Chat, für die Bridges ohne
/// Provisioning-API (Discord v0.7, Google Chat) und als Rückfall, wenn die
/// API von hier aus nicht erreichbar ist. Die Seite „Netze verbinden“
/// (`networks_page.dart`, Zustandslogik in `network_accounts.dart`) nutzt
/// das; bridgev2-Bridges fragt sie sonst über die API.
///
/// Zwei Quellen:
/// * **Ohne Befehl:** bridgev2-Bridges schreiben bei Fehlern (abgemeldet,
///   Anmeldung abgelaufen, unbekannter Fehler, länger getrennt) und bei der
///   Erholung danach eine Meldung in den Bot-Chat, mit dem Zustand als JSON im
///   Feld `fi.mau.bridge_state` (`bridge.bridge_status_notices: errors`, der
///   Standard). [latestBridgeNotice] liest nur die lokale Datenbank.
/// * **Auf Tipp:** [checkBridge] schickt genau einen Befehl an den Bot
///   (`list-logins`, alte Bridges `ping`), stumm. Nie automatisch, nie
///   periodisch (am 15.12.2026 kamen sonst Dutzende Mitteilungen von Steam).

/// Eine Bridge und der eine Befehl, mit dem man sie im Bot-Chat prüft.
class BridgeSpec {
  final String label;
  final String asset;
  final String botLocalpart;

  /// Der eine Befehl, den die Prüfung schickt.
  final String command;

  const BridgeSpec(this.label, this.asset, this.botLocalpart, this.command);

  /// Name in der Oberfläche: übersetzt, wo er kein Eigenname ist. [label]
  /// bleibt der feste Name (Logs).
  String displayName(L10n l10n) => switch (asset) {
    'email' => l10n.networkEmail,
    'zuhause' => l10n.networkHome,
    _ => label,
  };

  bool get isLegacy => command == 'ping';
}

/// Wie gut es einer Bridge geht, für Symbol und Farbe.
enum BridgeHealth { ok, pending, warning, error, unknown }

/// Gesundheit zu einem bridgev2-Zustand (`status.BridgeStateEvent`).
BridgeHealth bridgeStateHealth(String state) => switch (state) {
  'CONNECTED' || 'RUNNING' => BridgeHealth.ok,
  'CONNECTING' || 'STARTING' || 'BACKFILLING' => BridgeHealth.pending,
  'TRANSIENT_DISCONNECT' => BridgeHealth.warning,
  'BAD_CREDENTIALS' ||
  'LOGGED_OUT' ||
  'UNKNOWN_ERROR' ||
  'BRIDGE_UNREACHABLE' ||
  'UNCONFIGURED' => BridgeHealth.error,
  _ => BridgeHealth.unknown,
};

/// Text zu einem bridgev2-Zustand in der Sprache der App; unbekannte
/// Zustände so, wie die Bridge sie nennt.
String bridgeStateText(L10n l10n, String state) => switch (state) {
  'CONNECTED' => l10n.bridgeStateConnected,
  'RUNNING' => l10n.bridgeStateRunning,
  'CONNECTING' || 'STARTING' || 'BACKFILLING' => l10n.bridgeStateConnecting,
  'TRANSIENT_DISCONNECT' => l10n.bridgeStateDisconnected,
  'BAD_CREDENTIALS' => l10n.bridgeStateBadCredentials,
  'LOGGED_OUT' => l10n.bridgeStateLoggedOut,
  'UNKNOWN_ERROR' => l10n.bridgeStateError,
  'BRIDGE_UNREACHABLE' => l10n.bridgeStateUnreachable,
  'UNCONFIGURED' => l10n.bridgeStateUnconfigured,
  _ => state,
};

/// Warum eine Prüfung kein Ergebnis hat. Gespeichert wird die Art, der Text
/// kommt erst in der Anzeige ([text]).
enum BridgeCheckFailure {
  noReply,
  notConfigured,
  notManagementRoom,
  commandNotSent;

  String text(L10n l10n) => switch (this) {
    noReply => l10n.bridgeCheckNoReply,
    notConfigured => l10n.bridgeCheckNotConfigured,
    notManagementRoom => l10n.bridgeCheckNotManagementRoom,
    commandNotSent => l10n.bridgeCheckCommandNotSent,
  };
}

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
  String summary(L10n l10n) {
    final who = id.isEmpty
        ? l10n.account
        : name.isEmpty || name == id
        ? id
        : '$name ($id)';
    if (state.isEmpty) return who;
    return '$who – ${bridgeStateText(l10n, state)}';
  }
}

/// Ergebnis einer Prüfung auf Tipp.
class BridgeCheck {
  final DateTime checkedAt;
  final List<BridgeLogin> logins;

  /// Die Bridge hat geantwortet, dass niemand angemeldet ist.
  final bool notLoggedIn;

  /// Keine Antwort, kein Bot, Befehl nicht gesendet …
  final BridgeCheckFailure? failure;

  /// Bot, an dem es scheiterte (aus [BridgeBotException]); macht den Text zu
  /// [failure] genauer.
  final String? failureBot;

  /// Text einer anderen Ausnahme (`'$e'`), zur Anzeige wie er ist.
  final String? error;

  /// Man ist in keinem Bot-Chat der Bridge (etwa verlassen): Es gab nichts
  /// zu fragen, der Anmeldestand ist unbekannt – nicht „nicht angemeldet“.
  final bool noBotChat;

  /// Antwort, die der Parser nicht verstand (gekürzt), zur Fehlersuche.
  final String? raw;

  const BridgeCheck({
    required this.checkedAt,
    this.logins = const [],
    this.notLoggedIn = false,
    this.failure,
    this.failureBot,
    this.error,
    this.noBotChat = false,
    this.raw,
  });

  /// Aus einer Ausnahme beim Prüfen: bekannte Fälle als [failure].
  factory BridgeCheck.failed(Object e) => BridgeCheck(
    checkedAt: DateTime.now(),
    failure: switch (e) {
      TimeoutException() => BridgeCheckFailure.noReply,
      BridgeBotException(notConfigured: true) =>
        BridgeCheckFailure.notConfigured,
      BridgeBotException() => BridgeCheckFailure.commandNotSent,
      _ => null,
    },
    failureBot: e is BridgeBotException ? e.botId : null,
    error: e is TimeoutException || e is BridgeBotException ? null : '$e',
  );

  /// [failure] oder [error] zur Anzeige, null ohne Fehler.
  String? errorText(L10n l10n) => switch ((failure, failureBot)) {
    (
      BridgeCheckFailure.commandNotSent || BridgeCheckFailure.notConfigured,
      final String bot,
    ) =>
      BridgeBotException(
        bot,
        notConfigured: failure == BridgeCheckFailure.notConfigured,
      ).message(l10n),
    _ => failure?.text(l10n) ?? error,
  };

  BridgeHealth get health {
    if (failure != null || error != null) return BridgeHealth.error;
    if (noBotChat) return BridgeHealth.unknown;
    if (notLoggedIn) return BridgeHealth.warning;
    if (logins.isEmpty) return BridgeHealth.unknown;
    var worst = BridgeHealth.ok;
    for (final login in logins) {
      final h = login.state.isEmpty
          ? BridgeHealth.ok
          : bridgeStateHealth(login.state);
      if (h.index > worst.index) worst = h;
    }
    return worst;
  }

  Map<String, Object?> toJson() => {
    'checkedAt': checkedAt.millisecondsSinceEpoch,
    'logins': logins.map((l) => l.toJson()).toList(),
    'notLoggedIn': notLoggedIn,
    'failure': failure?.name,
    'failureBot': failureBot,
    'error': error,
    'noBotChat': noBotChat,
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
    failure: BridgeCheckFailure.values.asNameMap()[json['failure']],
    failureBot: json['failureBot'] as String?,
    error: json['error'] as String?,
    noBotChat: json['noBotChat'] == true,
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

// „You're not logged in“ (bridgev2, Discord), „That command requires you to
// be logged in.“ (mautrix-python, Google Chat bei `ping` ohne Anmeldung).
final _notLoggedIn = RegExp(
  r"(not|n't) logged in|requires you to be logged in",
  caseSensitive: false,
);

// mautrix-python: Befehl außerhalb des Verwaltungsraums.
final _managementOnly = RegExp(
  r'you may only run it in management rooms',
  caseSensitive: false,
);

// Discord: Token gespeichert, aber keine Verbindung.
final _loggedInButDead = RegExp(
  r'logged in, but the .* connection seems to be dead|'
  r'token stored, but are not connected',
  caseSensitive: false,
);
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
///
/// Antworten (Quelltext der Bridges, Stand 15.12.2026):
/// * Discord v0.7.7: „You're logged in as @%s (`%s`)“, „You're not logged
///   in“, „You're logged in, but the Discord connection seems to be dead 💥“,
///   „You have a Discord token stored, but are not connected for some reason“.
/// * Google Chat: „You're logged in as Name &lt;mail&gt; (id)“; ohne
///   Anmeldung „That command requires you to be logged in.“
BridgeCheck parsePingReply(String reply, DateTime at) {
  final text = reply.split('\n').first;
  if (_managementOnly.hasMatch(text)) {
    return BridgeCheck(
      checkedAt: at,
      failure: BridgeCheckFailure.notManagementRoom,
    );
  }
  if (_loggedInButDead.hasMatch(text)) {
    return BridgeCheck(
      checkedAt: at,
      logins: const [
        BridgeLogin(id: '', name: '', state: 'TRANSIENT_DISCONNECT'),
      ],
    );
  }
  if (_notLoggedIn.hasMatch(text)) {
    return BridgeCheck(checkedAt: at, notLoggedIn: true);
  }
  final m = _loggedInAs.firstMatch(text);
  if (m != null) {
    final who = _unescape(m.group(1)!)
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'[*`]'), '')
        .trim();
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

/// Die neueste Zustandsmeldung des Bots, nur aus der lokalen Datenbank (kein
/// Befehl, keine Anfrage an den Server).
Future<BridgeNotice?> latestBridgeNotice(Client client, String botId) async {
  BridgeNotice? latest;
  for (final room in bridgeBotChats(client, botId)) {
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

const bridgeStatusStoreKey = 'messenger.bridge_status';

/// Obergrenze für eine ganze Prüfung (Chat suchen, stumm schalten, senden,
/// Antwort abwarten): Hängt eine Bridge, bekommt sie trotzdem ein Ergebnis.
const bridgeCheckTimeout = Duration(seconds: 45);

/// [checkBridge] mit [bridgeCheckTimeout]; scheitert nie.
Future<BridgeCheck> checkBridgeGuarded(
  Future<BridgeCheck> Function() check, {
  Duration timeout = bridgeCheckTimeout,
}) async {
  try {
    return await check().timeout(timeout);
  } catch (e) {
    return BridgeCheck.failed(e);
  }
}

/// Ob [check] aus einem früheren Lauf stammt als dem letzten „Zustand
/// prüfen“ (etwa weil die App während der Prüfung geschlossen wurde).
bool isStaleCheck(BridgeCheck check, DateTime? lastRun) =>
    lastRun != null && check.checkedAt.isBefore(lastRun);

/// Prüft eine Bridge mit genau einem Befehl an ihren Bot. Ohne Bot auf dem
/// Server oder ohne Chat mit ihm schickt sie nichts.
///
/// Mit [createBotChat] legt sie einen fehlenden Bot-Chat an (stumm, in der
/// Chatliste versteckt) und fragt dann: für Discord und Google Chat, die keine
/// Provisioning-API haben und deren Bot-Chat verlassen sein kann.
Future<BridgeCheck> checkBridge(
  Client client,
  BridgeSpec spec, {
  bool createBotChat = false,
}) async {
  final now = DateTime.now();
  final botId = '@${spec.botLocalpart}:${client.userID!.domain}';
  if (!await bridgeBotExists(client, botId)) {
    return BridgeCheck(
      checkedAt: now,
      failure: BridgeCheckFailure.notConfigured,
    );
  }
  // Ohne Bot-Chat (nie angelegt oder verlassen) gibt es nichts zu fragen;
  // dafür keinen Chat anlegen. Angemeldet kann man trotzdem sein: Zuhause,
  // Discord und Google Chat liefen am 15.12.2026 mit verlassenem Bot-Chat.
  if (!createBotChat && bridgeBotChats(client, botId).isEmpty) {
    return BridgeCheck(checkedAt: now, noBotChat: true);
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
    return BridgeCheck.failed(e);
  }
}
