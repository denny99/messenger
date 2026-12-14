import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/networks/networks_page.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wer aus dem Adressbuch bei WhatsApp ist, ohne dass es schon einen Chat
/// gibt, und das Anlegen eines neuen WhatsApp- oder Signal-Chats.
///
/// Die WhatsApp-Bridge legt für jeden Kontakt, den WhatsApp ihr meldet, einen
/// Nutzer `@whatsapp_<Nummer>` mit Profil an. Gibt es dieses Profil, ist die
/// Nummer bei WhatsApp. Für Signal verrät die Bridge das nicht (die Nutzer
/// heißen nach ihrer UUID), dort bleibt nur der Versuch.
class NetworkReach {
  NetworkReach._();

  static const _prefsKey = 'com.deltastone.chat.network_reach.whatsapp';

  /// Wie lange ein „nicht bei WhatsApp“ gilt, bevor die App neu fragt.
  static const _negativeTtl = Duration(days: 7);

  /// Zählt hoch, wenn sich etwas geändert hat; Listen bauen dann neu.
  static final changed = ValueNotifier<int>(0);

  /// Nummer (nur Ziffern) → bei WhatsApp. Fehlt eine Nummer, ist sie noch
  /// nicht geprüft.
  static final Map<String, bool> _whatsapp = {};
  static final Map<String, DateTime> _checkedAt = {};
  static bool _loaded = false;
  static bool _running = false;

  static bool isOnWhatsApp(String digits) => _whatsapp[digits] ?? false;

  /// Die Nummern einer Person, gekürzt auf Ziffern, ohne Doppelte; Handys
  /// (deutsche 015x/016x/017x) zuerst.
  static List<String> phoneDigits(ContactPerson person) {
    final all = {
      for (final phone in person.phones) ?normalizePhone(phone.value),
    }.toList();
    bool mobile(String d) => RegExp(r'^491[567]').hasMatch(d);
    all.sort((a, b) => (mobile(a) ? 0 : 1).compareTo(mobile(b) ? 0 : 1));
    return all;
  }

  /// Die erste Nummer der Person, die bei WhatsApp ist, wenn es noch keinen
  /// WhatsApp-Chat mit ihr gibt.
  static String? whatsAppWithoutChat(ContactPerson person) {
    if (person.networks.contains(ChatNetwork.whatsapp)) return null;
    return phoneDigits(person).firstWhereOrNull(isOnWhatsApp);
  }

  static Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((digits, value) {
        final entry = value as List<dynamic>;
        _whatsapp[digits] = entry[0] as bool;
        _checkedAt[digits] = DateTime.fromMillisecondsSinceEpoch(
          entry[1] as int,
        );
      });
    } catch (e, s) {
      Logs().w('WhatsApp-Kontakte nicht geladen', e, s);
    }
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        for (final e in _whatsapp.entries)
          e.key: [e.value, _checkedAt[e.key]!.millisecondsSinceEpoch],
      }),
    );
  }

  /// Fragt für die Nummern der [people] ohne WhatsApp-Chat nach, ob es den
  /// WhatsApp-Nutzer der Bridge gibt. Höchstens vier Anfragen gleichzeitig;
  /// ein „nein“ gilt eine Woche.
  static Future<void> check(Client client, List<ContactPerson> people) async {
    await _load();
    if (_running) return;
    final now = DateTime.now();
    final todo = <String>{
      for (final person in people)
        if (!person.networks.contains(ChatNetwork.whatsapp))
          for (final digits in phoneDigits(person))
            if (_whatsapp[digits] != true &&
                (_checkedAt[digits] == null ||
                    now.difference(_checkedAt[digits]!) > _negativeTtl))
              digits,
    }.toList();
    if (todo.isEmpty) {
      changed.value++;
      return;
    }
    _running = true;
    final domain = client.userID!.domain;
    var found = 0;
    try {
      var next = 0;
      Future<void> worker() async {
        while (next < todo.length) {
          final digits = todo[next++];
          bool? result;
          try {
            await client.getUserProfile(
              '@whatsapp_$digits:$domain',
              maxCacheAge: const Duration(days: 7),
            );
            result = true;
          } on MatrixException catch (e) {
            if (e.error == MatrixError.M_NOT_FOUND) result = false;
          } catch (_) {
            // Netzfehler: beim nächsten Mal wieder fragen.
          }
          if (result == null) continue;
          _whatsapp[digits] = result;
          _checkedAt[digits] = DateTime.now();
          if (result) found++;
        }
      }

      await Future.wait([for (var i = 0; i < 4; i++) worker()]);
      await _save();
    } finally {
      _running = false;
    }
    Logs().i(
      'WhatsApp-Kontakte geprüft: ${todo.length} Nummern, $found bei WhatsApp',
    );
    changed.value++;
  }
}

/// Der Bot der Bridge für [network], wenn sie neue Chats per Nummer anlegt.
String? _botLocalpart(ChatNetwork network) => switch (network) {
  ChatNetwork.whatsapp => 'whatsappbot',
  ChatNetwork.signal => 'signalbot',
  _ => null,
};

/// Das Netz kennt die Nummer nicht.
class NotOnNetworkException implements Exception {
  final ChatNetwork network;
  final String digits;

  const NotOnNetworkException(this.network, this.digits);

  @override
  String toString() => '+$digits ist nicht bei ${network.label}.';
}

final _matrixToRoom = RegExp(r'matrix\.to/#/((?:!|%21)[^)\s"<>?]+)');

/// Die Raum-ID aus der Antwort der Bridge auf `start-chat`, also aus dem
/// matrix.to-Link auf den Chat („Created chat with … at [Name](https://matrix.to/#/!…)“).
@visibleForTesting
String? roomIdFromStartChatReply(String reply) {
  final match = _matrixToRoom.firstMatch(reply);
  if (match == null) return null;
  return Uri.decodeComponent(match.group(1)!);
}

/// Legt über die Bridge einen Chat mit der Nummer [digits] (nur Ziffern, mit
/// Ländervorwahl) an, tritt ihm bei und gibt die Raum-ID zurück. Gab es den
/// Chat schon, kommt dessen ID.
Future<String> startNetworkChat(
  Client client,
  ChatNetwork network,
  String digits,
) async {
  final bot = _botLocalpart(network);
  if (bot == null) {
    throw UnsupportedError('${network.label}: kein Chat per Nummer');
  }
  final reply = await bridgeCommandReply(
    client,
    bot,
    'start-chat +$digits',
    timeout: const Duration(seconds: 60),
  );
  final roomId = roomIdFromStartChatReply(reply);
  if (roomId == null) {
    if (reply.toLowerCase().contains('not found') ||
        reply.toLowerCase().contains('not on whatsapp') ||
        reply.toLowerCase().contains('not registered')) {
      if (network == ChatNetwork.whatsapp) {
        NetworkReach._whatsapp[digits] = false;
        NetworkReach._checkedAt[digits] = DateTime.now();
        unawaited(NetworkReach._save());
      }
      throw NotOnNetworkException(network, digits);
    }
    throw Exception(reply.split('\n').first);
  }
  // Die Bridge lädt einen in den neuen Chat ein (oder tritt per
  // Double-Puppeting selbst bei); beides abwarten, eine Einladung annehmen.
  var room = client.getRoomById(roomId);
  if (room == null) {
    await client
        .waitForRoomInSync(roomId, join: true, invite: true)
        .timeout(const Duration(seconds: 30));
    room = client.getRoomById(roomId);
  }
  if (room != null && room.membership == Membership.invite) {
    await room.join();
  }
  if (network == ChatNetwork.whatsapp) {
    NetworkReach._whatsapp[digits] = true;
    NetworkReach._checkedAt[digits] = DateTime.now();
    unawaited(NetworkReach._save());
  }
  return roomId;
}
