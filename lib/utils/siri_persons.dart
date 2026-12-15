import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/apns_push.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Messenger: Siri kennt jede Person nur einmal, auch wenn sie über mehrere
/// Netze schreibt (je Netz ein Geist der Bridge, `@signal_…`,
/// `@whatsapp_…`). Die App schreibt dafür bei jeder Änderung der
/// Personen-Chats eine Zuordnung Geist → Person in die App Group
/// (`siri_persons`, ios/Runner/SiriConversations.swift). Die Notification
/// Service Extension spendet damit den Absender als `person:<Schlüssel>`;
/// schickt Siri an ihn, kommt die Nachricht mit der Nutzlast
/// `client|person:<Schlüssel>|` hier an, und [siriPersonRoom] wählt den
/// Kanal wie der Personen-Chat.

/// Kennung einer Person bei Siri (`customIdentifier`) und im Raum-Teil der
/// Nutzlast; gleich in SiriConversations.swift.
const siriPersonPrefix = 'person:';

/// Höchstens so viele Geister in der Zuordnung, die neuesten Personen zuerst.
const siriPersonsMax = 300;

/// Gerätespeicher: dieselbe Zuordnung für die Engine ohne Oberfläche, die
/// das Adressbuch nicht lesen kann (ihr Index kennt dann nur einen Teil der
/// Person).
const _storeKey = 'com.deltastone.siri_persons';

/// Geist-MXID → `{person, name, client}` für alle Personen mit Einzelchats;
/// Gruppen und Bot-Chats (Räume ohne Person) fehlen.
Map<String, Map<String, String>> siriPersonMapping(
  Map<String, PersonChatIndex> indexByClient, {
  int max = siriPersonsMax,
}) {
  final people = [
    for (final MapEntry(key: clientName, value: index) in indexByClient.entries)
      for (final chat in index.byKey.values)
        if (!chat.isRoomOnly) (clientName, chat),
  ].sortedBy((e) => e.$2.newestChat.room.latestEventReceivedTime).reversed;
  final mapping = <String, Map<String, String>>{};
  for (final (clientName, chat) in people) {
    for (final c in chat.chats) {
      if (mapping.length >= max) return mapping;
      mapping[c.userId] ??= {
        'person': chat.key,
        'name': chat.name,
        'client': clientName,
      };
    }
  }
  return mapping;
}

/// Der Raum, in den eine Nachricht von Siri an die Person [personKey] geht:
/// der Standard-Kanal des Personen-Chats ([defaultChannelRoom]).
///
/// Die Person kommt aus dem Index der App, sonst aus einem frisch gebauten
/// (Engine ohne Oberfläche); dazu alle Einzelchats mit den Geistern, die
/// [memberIds] (die gespeicherte Zuordnung) dieser Person zuordnet.
Room? siriPersonRoom(
  Client client,
  String personKey, {
  Iterable<String> memberIds = const [],
  PersonChatIndex? index,
}) {
  final live = PersonChats.existing(client)?.index.value;
  index ??= live != null && live.ready ? live : buildPersonChatIndex(client);
  final chat = index.find(personKey, client: client);
  final members = memberIds.toSet();
  final rooms = <Room>{
    if (chat != null && !chat.isRoomOnly) ...chat.rooms,
    if (members.isNotEmpty)
      for (final room in client.rooms)
        if (room.membership == Membership.join &&
            members.contains(ContactChat.fromRoom(room)?.userId))
          room,
  };
  if (rooms.isEmpty) return null;
  return defaultChannelRoom(rooms, client.userID);
}

/// Wie [siriPersonRoom], mit den Geistern aus dem Gerätespeicher.
Future<Room?> resolveSiriPersonRoom(Client client, String personKey) async {
  return siriPersonRoom(
    client,
    personKey,
    memberIds: await SiriPersons.storedMembers(client.clientName, personKey),
  );
}

/// Hält die Zuordnung in der App Group aktuell (nur iPhone), entprellt.
abstract final class SiriPersons {
  static final _clients = <String, Client>{};
  static Timer? _debounce;
  static String? _lastSent;

  static void watch(Client client) {
    if (!PlatformInfos.isIOS || _clients.containsKey(client.clientName)) {
      return;
    }
    _clients[client.clientName] = client;
    PersonChats.of(client).index.addListener(_schedule);
    _schedule();
  }

  static void unwatch(Client client) {
    if (_clients.remove(client.clientName) == null) return;
    PersonChats.of(client).index.removeListener(_schedule);
    _schedule();
  }

  /// Höchstens alle drei Sekunden; der Index wird bei Sync-Verkehr alle zwei
  /// Sekunden neu gebaut, ein zurückgesetzter Timer liefe nie ab.
  static void _schedule() {
    _debounce ??= Timer(const Duration(seconds: 3), () {
      _debounce = null;
      unawaited(
        _write().catchError((Object e, StackTrace s) {
          Logs().w('Personen für Siri nicht gespeichert', e, s);
        }),
      );
    });
  }

  static Future<void> _write() async {
    final indexes = {
      for (final MapEntry(key: name, value: client) in _clients.entries)
        name: PersonChats.of(client).index.value,
    };
    // Vor dem ersten fertigen Index nichts überschreiben.
    if (indexes.values.any((i) => !i.ready)) return;
    final mapping = siriPersonMapping(indexes);
    // Sortiert, damit nur eine echte Änderung neu schreibt.
    final json = jsonEncode(
      Map.fromEntries(mapping.entries.sortedBy((e) => e.key)),
    );
    if (json == _lastSent) return;
    await ApnsPush.setSiriPersons(mapping);
    await (await SharedPreferences.getInstance()).setString(_storeKey, json);
    _lastSent = json;
  }

  /// Die Geister der Person [personKey] aus der zuletzt geschriebenen
  /// Zuordnung.
  static Future<Set<String>> storedMembers(
    String clientName,
    String personKey,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return membersOf(prefs.getString(_storeKey), clientName, personKey);
  }
}

/// Die Geister der Person [personKey] in der Zuordnung [json].
Set<String> membersOf(String? json, String clientName, String personKey) {
  if (json == null) return const {};
  try {
    final mapping = jsonDecode(json);
    if (mapping is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in mapping.entries)
        if (key is String &&
            value is Map &&
            value['person'] == personKey &&
            value['client'] == clientName)
          key,
    };
  } on FormatException {
    return const {};
  }
}
