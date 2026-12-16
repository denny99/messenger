// Messenger: wo eine neue Gruppe lebt (Matrix oder ein Netz) und wer
// hineinpasst.
//
// Eine Gruppe lebt in genau einem Netz. Lädt man Ghosts (@whatsapp_…) in
// einen reinen Matrix-Raum ein, übergeht die bridgev2-Bridge das (mautrix-go
// `bridgev2/queue.go`: nur Portale und `is_direct`); die Leute bekämen nie
// etwas. Deshalb wählt man zuerst das Netz. Für ein Netz legt die Bridge die
// Gruppe über die Provisioning-API im Netz selbst an
// (`POST /v3/create_group/{type}`, `provisionutil.CreateGroup`); welche
// Gruppentypen und Felder sie kann, steht in `GET /v3/capabilities` unter
// `group_creation`.

import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/networks/bridge_status.dart';
import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/person_chat/disappearing_timer.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wo eine neue Gruppe lebt: Matrix (eigener Server) oder ein Netz.
class GroupHome {
  final ChatNetwork network;

  /// Die Bridge des Netzes; null für Matrix.
  final NetworkSpec? spec;

  /// Was die Bridge anlegen kann; leer bei Matrix.
  final List<BridgeGroupType> types;

  /// Angemeldete Konten im Netz, ohne abgemeldete; leer bei Matrix.
  final List<NetworkAccount> accounts;

  /// Warum hier keine Gruppe geht (wird grau gezeigt); null = geht.
  final String? unavailableReason;

  const GroupHome({
    required this.network,
    this.spec,
    this.types = const [],
    this.accounts = const [],
    this.unavailableReason,
  });

  static const matrix = GroupHome(network: ChatNetwork.matrix);

  bool get isMatrix => spec == null;
  bool get available => unavailableReason == null;
  String get label => spec?.label ?? 'Matrix';

  /// Zeile unter dem Namen in der Auswahl.
  String get subtitle {
    if (!available) return unavailableReason!;
    if (isMatrix) return 'Raum auf deinem Server, für Matrix-Nutzer';
    final account = accounts.length == 1
        ? ' · ${accounts.single.title}'
        : ' · ${accounts.length} Konten';
    return 'Echte $label-Gruppe$account';
  }
}

/// Das Netz, dessen Ghosts die Bridge [spec] anlegt (Präfix = slug).
ChatNetwork? chatNetworkOf(NetworkSpec spec) => ChatNetwork.values
    .firstWhereOrNull((n) => n.ghostPrefix == (spec.slug ?? spec.asset));

/// Was aus dem Stand eines Netzes für neue Gruppen folgt; null, wenn das Netz
/// nicht in die Auswahl gehört (auf dem Server nicht eingerichtet oder nicht
/// verbunden). Verbundene Netze, die keine Gruppe anlegen können, kommen mit
/// einem kurzen Grund ([GroupHome.unavailableReason]).
GroupHome? groupHomeOf(
  NetworkOverview overview, {
  ProvisioningCapabilities? capabilities,
  Object? capabilitiesError,
}) {
  final spec = overview.spec;
  final network = chatNetworkOf(spec);
  if (network == null || overview.notConfigured) return null;
  if (!overview.connected) {
    // Ohne Konto keine Gruppe. Ein Fehler beim Laden heißt aber nicht „nicht
    // verbunden“: dann grau mit dem Fehler.
    final error = overview.error;
    if (error == null) return null;
    return GroupHome(network: network, spec: spec, unavailableReason: error);
  }
  final accounts = overview.accounts
      .where((a) => a.health != BridgeHealth.error)
      .toList();
  final types = capabilities?.groupTypes ?? const <BridgeGroupType>[];
  final String? reason;
  if (!spec.usesProvisioning) {
    reason = 'Die Bridge kann keine Gruppen anlegen';
  } else if (overview.provisioningUnavailable) {
    reason = 'Bridge von hier aus nicht erreichbar';
  } else if (accounts.isEmpty) {
    reason = 'Abgemeldet, unter „Netze“ neu verbinden';
  } else if (capabilitiesError != null) {
    reason = 'Bridge antwortet nicht: $capabilitiesError';
  } else if (types.isEmpty) {
    reason = 'Die Bridge kann keine Gruppen anlegen';
  } else {
    reason = null;
  }
  return GroupHome(
    network: network,
    spec: spec,
    types: types,
    accounts: accounts,
    unavailableReason: reason,
  );
}

/// Lädt Stand und Fähigkeiten der Bridge [spec]; null wie bei [groupHomeOf]
/// oder wenn schon das Laden scheitert.
Future<GroupHome?> loadGroupHome(
  Client client,
  SharedPreferences store,
  NetworkSpec spec,
) async {
  final NetworkOverview overview;
  try {
    overview = await loadNetworkOverview(client, store, spec);
  } catch (e, s) {
    Logs().w('Neue Gruppe: ${spec.label} nicht geladen', e, s);
    return null;
  }
  if (!overview.connected ||
      !spec.usesProvisioning ||
      overview.provisioningUnavailable) {
    return groupHomeOf(overview);
  }
  final api = provisioningFor(client, spec);
  try {
    return groupHomeOf(overview, capabilities: await api.capabilities());
  } catch (e) {
    Logs().w('Neue Gruppe: Fähigkeiten von ${spec.label}', e);
    return groupHomeOf(overview, capabilitiesError: e);
  } finally {
    api.close();
  }
}

/// Reihenfolge der Auswahl: Matrix, dann die Netze, die gehen, dann die
/// grauen, jeweils wie unter „Netze“.
List<GroupHome> sortGroupHomes(Iterable<GroupHome> homes) {
  int order(GroupHome h) =>
      h.isMatrix ? -1 : networkSpecs.indexOf(h.spec!) + (h.available ? 0 : 100);
  return homes.toList()..sort((a, b) => order(a).compareTo(order(b)));
}

/// Deutscher Name eines Gruppentyps; sonst die Beschreibung der Bridge.
String groupTypeLabel(BridgeGroupType type) => switch (type.id) {
  'group' => 'Gruppe',
  'supergroup' => 'Supergruppe',
  'channel' => 'Kanal',
  'space' || 'community' => 'Community',
  _ => type.description.isNotEmpty ? type.description : type.id,
};

/// Selbstlöschende Nachrichten, wie der Typ sie beim Anlegen erlaubt; null,
/// wenn das Feld fehlt.
DisappearingCapability? groupDisappearing(BridgeGroupType type) {
  final settings = type.disappear.settings;
  if (!type.disappear.allowed || settings == null) return null;
  return DisappearingCapability.fromRoomFeatures({
    'disappearing_timer': settings,
  });
}

/// Jemand, der in die Gruppe kann: ein Ghost im gewählten Netz oder ein
/// Matrix-Nutzer.
class GroupCandidate {
  final String userId;
  final String name;

  /// Nummer, Adresse oder Matrix-ID, wenn sie hilft, Gleichnamige zu
  /// unterscheiden.
  final String? detail;
  final Uri? avatarUrl;

  /// Die zusammengeführte Person dahinter (Bild aus dem Adressbuch, Nummern);
  /// null bei Treffern aus dem Nutzerverzeichnis.
  final ContactPerson? person;

  const GroupCandidate({
    required this.userId,
    required this.name,
    this.detail,
    this.avatarUrl,
    this.person,
  });

  /// Passt zur Suche: Name, Matrix-ID, Nummer oder Name der Person.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q) ||
        userId.toLowerCase().contains(q) ||
        (detail?.toLowerCase().contains(q) ?? false)) {
      return true;
    }
    return person?.matches(q) ?? false;
  }

  @override
  bool operator ==(Object other) =>
      other is GroupCandidate && other.userId == userId;

  @override
  int get hashCode => userId.hashCode;
}

String? _detailOf(ChatNetwork network, String userId, {String? phoneDigits}) {
  if (network == ChatNetwork.matrix) return userId;
  final digits =
      phoneDigits ?? RegExp(r'^@whatsapp_(\d+):').firstMatch(userId)?.group(1);
  if (digits != null) return '+$digits';
  return emailOfGhost(userId);
}

/// Die Leute für eine Gruppe in [network]:
/// - von jeder Person aus [people] die Chats in diesem Netz, auch bei
///   zusammengeführten Personen, deren übrige Chats woanders sind,
/// - Kontakte ohne Chat aus dem Netz (Steam-Freunde),
/// - bei WhatsApp Adressbuch-Nummern, die dort sind ([whatsAppDigits], aus
///   `NetworkReach`): ihr Ghost heißt `@whatsapp_<Nummer>`,
/// - Treffer aus dem Nutzerverzeichnis ([directory]), die ins Netz gehören.
///
/// Ghosts zählen nur vom eigenen Server (fremde gehören zu fremden Bridges);
/// nie man selbst, nie Bridge-Bots, nie Claude-Code-Sitzungen.
List<GroupCandidate> groupCandidates(
  ChatNetwork network,
  List<ContactPerson> people, {
  required String ownUserId,
  Iterable<Profile> directory = const [],
  String? Function(ContactPerson person)? whatsAppDigits,
}) {
  final domain = ownUserId.domain;
  bool fits(String userId) =>
      userId != ownUserId &&
      !network.isSessionNetwork &&
      !isBridgeBot(userId) &&
      ChatNetwork.ofUserId(userId) == network &&
      (network == ChatNetwork.matrix || userId.domain == domain);

  final seen = <String>{};
  final result = <GroupCandidate>[];
  void add(GroupCandidate candidate) {
    if (fits(candidate.userId) && seen.add(candidate.userId)) {
      result.add(candidate);
    }
  }

  for (final person in people) {
    for (final chat in person.chats) {
      if (chat.network != network) continue;
      add(
        GroupCandidate(
          userId: chat.userId,
          name: person.name,
          detail:
              _detailOf(network, chat.userId, phoneDigits: chat.phoneDigits) ??
              (chat.name != person.name ? chat.name : null),
          avatarUrl: chat.avatarUrl ?? person.avatarUrl,
          person: person,
        ),
      );
    }
    for (final contact in person.pending) {
      if (contact.network != network) continue;
      add(
        GroupCandidate(
          userId: contact.userId,
          name: person.name,
          detail: contact.name != person.name ? contact.name : null,
          person: person,
        ),
      );
    }
    if (network == ChatNetwork.whatsapp && domain != null) {
      final digits = whatsAppDigits?.call(person);
      if (digits != null) {
        add(
          GroupCandidate(
            userId: '@whatsapp_$digits:$domain',
            name: person.name,
            detail: '+$digits',
            avatarUrl: person.avatarUrl,
            person: person,
          ),
        );
      }
    }
  }
  for (final profile in directory) {
    final String userId = profile.userId;
    final name = stripNetworkSuffix(profile.displayName ?? '');
    add(
      GroupCandidate(
        userId: userId,
        name: name.isNotEmpty ? name : (userId.localpart ?? userId),
        detail: _detailOf(network, userId),
        avatarUrl: profile.avatarUrl,
      ),
    );
  }
  return result;
}

/// Länge wie in Go (`len` zählt UTF-8-Bytes): so prüft die Bridge.
int _goLength(String value) => utf8.encode(value).length;

/// Was am Formular noch fehlt, als Satz; null, wenn die Bridge es annehmen
/// sollte. Dieselben Regeln wie `provisionutil.CreateGroup`.
String? groupInputProblem(
  BridgeGroupType type, {
  required int participants,
  String name = '',
  String topic = '',
  String username = '',
}) {
  final p = type.participants;
  if (participants < p.minLength) {
    return p.minLength == 1
        ? 'Wähle mindestens eine Person aus.'
        : 'Wähle mindestens ${p.minLength} Personen aus.';
  }
  if (p.maxLength > 0 && participants > p.maxLength) {
    return 'Höchstens ${p.maxLength} Personen.';
  }
  String? field(GroupFieldCapability f, String value, String label) {
    if (!f.allowed && !f.required) return null;
    final v = value.trim();
    if (v.isEmpty) return f.required ? '$label fehlt.' : null;
    final length = _goLength(v);
    if (length < f.minLength) {
      return '$label: mindestens ${f.minLength} Zeichen.';
    }
    if (f.maxLength > 0 && length > f.maxLength) {
      return '$label ist zu lang (höchstens ${f.maxLength} Zeichen, '
          'Umlaute zählen doppelt).';
    }
    return null;
  }

  return field(type.name, name, 'Name') ??
      field(type.topic, topic, 'Beschreibung') ??
      field(type.username, username, 'Benutzername');
}

/// Der Body für `create_group` (`bridgev2.GroupCreateParams`). Nur, was der
/// Typ erlaubt; Teilnehmer als Ghost-MXIDs, die die Bridge selbst umsetzt.
Map<String, Object?> createGroupBody(
  BridgeGroupType type, {
  required List<String> participants,
  String name = '',
  String topic = '',
  String username = '',
  Uri? avatarUrl,
  Duration disappear = Duration.zero,
}) {
  final cap = groupDisappearing(type);
  return {
    'participants': participants,
    if ((type.name.allowed || type.name.required) && name.trim().isNotEmpty)
      'name': {'name': name.trim()},
    if ((type.topic.allowed || type.topic.required) && topic.trim().isNotEmpty)
      'topic': {'topic': topic.trim()},
    if ((type.username.allowed || type.username.required) &&
        username.trim().isNotEmpty)
      'username': username.trim(),
    if ((type.avatar.allowed || type.avatar.required) && avatarUrl != null)
      'avatar': {'url': avatarUrl.toString()},
    if (cap != null && disappear > Duration.zero && cap.supports(disappear))
      'disappear': buildDisappearingTimerContent(cap, disappear),
  };
}

/// Name eines Teilnehmers, den das Netz nicht aufgenommen hat: aus der
/// Auswahl ([names], Matrix-ID → Name), sonst der Name des Einzelchats
/// ([roomName]), sonst die Kennung.
String failedParticipantName(
  FailedGroupParticipant failed, {
  required Map<String, String> names,
  String? Function(String roomId)? roomName,
}) {
  final userId = failed.userId;
  if (userId != null && names[userId] != null) return names[userId]!;
  final dm = failed.dmRoomId;
  final fromRoom = dm == null ? null : roomName?.call(dm);
  if (fromRoom != null && fromRoom.isNotEmpty) return fromRoom;
  return userId ?? failed.networkUserId;
}

/// Warum jemand nicht in der Gruppe ist, auf Deutsch.
String failedParticipantReason(FailedGroupParticipant failed) {
  if (failed.inviteContent != null) {
    return 'Lässt sich wegen der Privatsphäre-Einstellungen nicht direkt '
        'hinzufügen. Eine Einladung per Nachricht geht.';
  }
  final reason = failed.reason;
  if (reason == 'error 403') {
    return 'Lässt sich wegen der Privatsphäre-Einstellungen nicht hinzufügen.';
  }
  return reason.isEmpty
      ? 'Vom Netz abgelehnt.'
      : 'Vom Netz abgelehnt ($reason).';
}

/// Wartet, bis der Portal-Raum [roomId] im Sync ist, und tritt bei, falls die
/// Bridge nur eingeladen hat (ohne Double-Puppeting). Null, wenn er in
/// [timeout] nicht kommt.
Future<Room?> joinPortalRoom(
  Client client,
  String roomId, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final id = RoomId(roomId);
  var room = client.getRoomById(id);
  if (room == null) {
    try {
      await client.waitForRoomInSync(id).timeout(timeout);
    } on TimeoutException {
      // Kann zwischen getRoomById und dem Warten schon da gewesen sein.
    }
    room = client.getRoomById(id);
  }
  if (room != null && room.membership == Membership.invite) {
    await room.join();
  }
  return room;
}
