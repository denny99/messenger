import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/network_reach.dart';
import 'package:fluffychat/networks/networks_page.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ein Steam-Freund (SteamID64 und Anzeigename).
class SteamFriend {
  final String steamId;
  final String name;

  const SteamFriend(this.steamId, this.name);

  String userId(Client client) => '@steam_$steamId:${client.userID!.domain}';
}

/// Die Steam-Freunde, auch die ohne Chat.
///
/// Die Steam-Bridge legt Chats erst an, wenn darin etwas geschrieben wird.
/// Mit dem Messenger-Patch (server/bridges/steam) liefert ihr Befehl
/// `friends` die ganze Freundesliste in einer Antwort. Ohne den Patch bleibt
/// `search`: Es sucht in den Freunden, auch nach der SteamID, und alle
/// SteamID64 beginnen mit 7656119. Die App fragt dann nach diesem Anfang und,
/// wo die Bridge bei zehn Treffern abschneidet, nach den nächsten Ziffern
/// weiter. Das Ergebnis hält sie einen halben Tag vor.
class SteamFriends {
  SteamFriends._();

  static const _prefsKey = 'com.deltastone.chat.steam_friends';
  static const _maxAge = Duration(hours: 12);
  static const _botLocalpart = 'steambot';

  /// Zählt hoch, wenn die Liste neu ist.
  static final changed = ValueNotifier<int>(0);

  static List<SteamFriend> _friends = const [];
  static DateTime? _loadedAt;
  static Future<void>? _running;
  static bool _restored = false;

  static List<SteamFriend> get friends => _friends;

  /// Die Freunde, mit denen es noch keinen Chat gibt.
  static List<SteamFriend> withoutChat(Client client) {
    final inRooms = <String>{
      for (final room in client.rooms)
        if (room.membership != Membership.leave) ...[
          ?room.directChatMatrixID,
          ...?room.summary.mHeroes,
        ],
    };
    return _friends.where((f) => !inRooms.contains(f.userId(client))).toList();
  }

  /// Die Freunde ohne Chat als Personen für die Kontaktliste.
  static List<PendingContact> pendingContacts(Client client) => [
    for (final f in withoutChat(client))
      PendingContact(f.userId(client), f.name, ChatNetwork.steam),
  ];

  /// Lädt die Liste, wenn sie fehlt oder alt ist ([force]: immer).
  static Future<void> refresh(Client client, {bool force = false}) {
    return _running ??= _refresh(
      client,
      force: force,
    ).whenComplete(() => _running = null);
  }

  static Future<void> _refresh(Client client, {required bool force}) async {
    await _restore();
    final at = _loadedAt;
    if (!force && at != null && DateTime.now().difference(at) < _maxAge) {
      return;
    }
    final me = client.userID;
    if (me == null) return;
    final botId = '@$_botLocalpart:${me.domain}';
    if (!await bridgeBotExists(client, botId)) return;
    final found = <String, SteamFriend>{};
    try {
      // Messenger-Patch der Steam-Bridge: `friends` liefert alle Freunde in
      // einer Antwort. Ohne den Patch („Unknown command“) wie früher suchen.
      final reply = await bridgeCommandReply(client, _botLocalpart, 'friends');
      if (isSteamFriendsReply(reply)) {
        for (final f in parseSteamSearchReply(reply)) {
          found[f.steamId] = f;
        }
      } else {
        await _search(client, '7656119', found, _SearchBudget(maxSearches));
      }
    } catch (e, s) {
      Logs().w('Steam-Freunde nicht geladen', e, s);
      return;
    }
    _friends = found.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _loadedAt = DateTime.now();
    changed.value++;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'at': _loadedAt!.millisecondsSinceEpoch,
          'friends': [
            for (final f in _friends) [f.steamId, f.name],
          ],
        }),
      );
    } catch (e) {
      Logs().w('Steam-Freunde nicht gespeichert', e);
    }
  }

  /// Höchstens so viele `search`-Befehle je Laden. Jede Antwort des Bots ist
  /// eine Nachricht (und eine Mitteilung); ohne Grenze verzweigte die Suche
  /// am 15.12.2026 endlos, weil die Bridge auch auf feinere Anfänge wieder
  /// zehn (nicht passende) Treffer lieferte.
  @visibleForTesting
  static const maxSearches = 20;

  static Future<void> _search(
    Client client,
    String prefix,
    Map<String, SteamFriend> found,
    _SearchBudget budget,
  ) async {
    if (!budget.take()) return;
    final reply = await bridgeCommandReply(
      client,
      _botLocalpart,
      'search $prefix',
    );
    if (!reply.contains('Search results')) {
      // Nicht angemeldet o. Ä.: keine Freunde, aber auch kein Fehler.
      Logs().i('Steam-Suche: ${reply.split('\n').first}');
      return;
    }
    final results = parseSteamSearchReply(reply);
    for (final f in results) {
      found[f.steamId] = f;
    }
    if (shouldRefineSteamSearch(prefix, results)) {
      for (var d = 0; d <= 9; d++) {
        await _search(client, '$prefix$d', found, budget);
      }
    }
  }

  static Future<void> _restore() async {
    if (_restored) return;
    _restored = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _loadedAt = DateTime.fromMillisecondsSinceEpoch(map['at'] as int);
      _friends = [
        for (final f in map['friends'] as List<dynamic>)
          SteamFriend((f as List<dynamic>)[0] as String, f[1] as String),
      ];
      changed.value++;
    } catch (e) {
      Logs().w('Steam-Freunde nicht gelesen', e);
    }
  }

  /// Legt über die Bridge den Chat mit [friend] an und gibt die Raum-ID.
  static Future<String> startChat(Client client, SteamFriend friend) =>
      startBridgeChat(client, ChatNetwork.steam, friend.steamId);
}

class _SearchBudget {
  int _left;

  _SearchBudget(this._left);

  bool take() {
    if (_left <= 0) return false;
    _left--;
    return true;
  }
}

/// Ob [reply] die Antwort auf `friends` ist („Steam friends (13): …“).
@visibleForTesting
bool isSteamFriendsReply(String reply) =>
    RegExp(r'^Steam friends \(\d+\):', multiLine: true).hasMatch(reply);

/// Ob nach [prefix] feiner gesucht werden muss: nur wenn die Bridge bei zehn
/// Treffern abgeschnitten hat, die wirklich mit [prefix] beginnen. Die Suche
/// der Bridge findet auch Treffer, die den Anfang nur irgendwo enthalten.
@visibleForTesting
bool shouldRefineSteamSearch(String prefix, List<SteamFriend> results) =>
    prefix.length < 17 &&
    results.where((f) => f.steamId.startsWith(prefix)).length >= 10;

final _resultLine = RegExp(r'^\s*\*\s*`(\d{17})`(?:\s*/\s*(.*))?$');
final _linkName = RegExp(r'^\[(.*?)\]\(');

/// Die Freunde aus der Antwort auf `search` („* `7656…` / [Name](matrix.to…)“).
@visibleForTesting
List<SteamFriend> parseSteamSearchReply(String reply) {
  final result = <SteamFriend>[];
  for (final line in const LineSplitter().convert(reply)) {
    final match = _resultLine.firstMatch(line);
    if (match == null) continue;
    final id = match.group(1)!;
    var rest = (match.group(2) ?? '').split(' - DM portal:').first.trim();
    final link = _linkName.firstMatch(rest);
    if (link != null) rest = link.group(1)!;
    result.add(SteamFriend(id, rest.isEmpty ? id : rest));
  }
  return result;
}
