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
import 'package:fluffychat/contacts/email_compose.dart';
import 'package:fluffychat/l10n/l10n.dart';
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
  bool get isMail => network == ChatNetwork.email;
  bool get available => unavailableReason == null;

  /// Name in der Oberfläche (Mail und Zuhause übersetzt).
  String displayName(L10n l10n) => spec?.displayName(l10n) ?? 'Matrix';

  /// Zeile unter dem Namen in der Auswahl.
  String subtitle(L10n l10n) {
    if (!available) return unavailableReason!;
    if (isMatrix) return l10n.newGroupMatrixSubtitle;
    final account = accounts.length == 1
        ? accounts.single.title
        : isMail
        ? l10n.newGroupMailboxCount(accounts.length)
        : l10n.newGroupAccountCount(accounts.length);
    final main = isMail
        ? l10n.newGroupMailSubtitle
        : l10n.newGroupNetworkSubtitle(displayName(l10n));
    return '$main · $account';
  }
}

/// Das Konto, mit dem die Gruppe angelegt wird, bevor man wählt. Bei Mail wie
/// bei einer neuen Einzel-Mail ([preferredEmailLogin]): das einzige Postfach
/// oder das, das zum Matrix-Konto passt; sonst null, man muss wählen. Bei
/// anderen Netzen das erste Konto.
String? preselectedAccount(GroupHome home, String ownUserId) {
  if (home.accounts.isEmpty) return null;
  if (!home.isMail) return home.accounts.first.id;
  // Login-IDs von matrimail sind `email:<Adresse>`; sonst steht die Adresse
  // im Titel (Profil der Bridge).
  final byLogin = <String, String>{
    for (final a in home.accounts)
      a.id.startsWith('email:')
              ? a.id
              : 'email:${a.title.contains('@') ? a.title : a.id}':
          a.id,
  };
  final login = preferredEmailLogin(byLogin.keys.toList(), ownUserId);
  return login == null ? null : byLogin[login];
}

final _emailAddress = RegExp(
  r'^[^\s@<>(),;:"]+@[^\s@<>(),;:"]+\.[^\s@<>(),;:"]+$',
);

/// Sieht aus wie eine Mail-Adresse (für die Eingabe von Hand).
bool isEmailAddress(String value) => _emailAddress.hasMatch(value.trim());

/// Das Netz, dessen Ghosts die Bridge [spec] anlegt (Präfix = slug).
ChatNetwork? chatNetworkOf(NetworkSpec spec) => ChatNetwork.values
    .firstWhereOrNull((n) => n.ghostPrefix == (spec.slug ?? spec.asset));

/// Was aus dem Stand eines Netzes für neue Gruppen folgt; null, wenn das Netz
/// nicht in die Auswahl gehört (auf dem Server nicht eingerichtet oder nicht
/// verbunden). Verbundene Netze, die keine Gruppe anlegen können, kommen mit
/// einem kurzen Grund ([GroupHome.unavailableReason]).
GroupHome? groupHomeOf(
  L10n l10n,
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
    final error = overview.errorText(l10n);
    if (error == null) return null;
    return GroupHome(network: network, spec: spec, unavailableReason: error);
  }
  final accounts = overview.accounts
      .where((a) => a.health != BridgeHealth.error)
      .toList();
  final types = capabilities?.groupTypes ?? const <BridgeGroupType>[];
  final String? reason;
  if (!spec.usesProvisioning) {
    reason = l10n.newGroupBridgeCannotCreate;
  } else if (overview.provisioningUnavailable) {
    reason = l10n.bridgeApiUnreachable;
  } else if (accounts.isEmpty) {
    reason = l10n.newGroupLoggedOut;
  } else if (capabilitiesError != null) {
    reason = l10n.newGroupBridgeNoAnswer(switch (capabilitiesError) {
      final LocalizedError e => e.message(l10n),
      final e => '$e',
    });
  } else if (types.isEmpty) {
    reason = l10n.newGroupBridgeCannotCreate;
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
  L10n l10n,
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
    return groupHomeOf(l10n, overview);
  }
  final api = provisioningFor(client, spec);
  try {
    return groupHomeOf(l10n, overview, capabilities: await api.capabilities());
  } catch (e) {
    Logs().w('Neue Gruppe: Fähigkeiten von ${spec.label}', e);
    return groupHomeOf(l10n, overview, capabilitiesError: e);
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

/// Name eines Gruppentyps in der Oberfläche; sonst die Beschreibung der
/// Bridge.
String groupTypeLabel(L10n l10n, BridgeGroupType type) => switch (type.id) {
  'group' => l10n.group,
  'supergroup' => l10n.newGroupTypeSupergroup,
  'channel' => l10n.newGroupTypeChannel,
  'space' || 'community' => l10n.newGroupTypeCommunity,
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
  if (isEmailAddress(userId)) return null;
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
/// - bei Mail die Adressen aus dem Adressbuch ohne Mail-Chat und eine von
///   Hand getippte Adresse ([typedAddress]): Sie gehen roh an die Bridge,
///   die sie selbst prüft,
/// - Treffer aus dem Nutzerverzeichnis ([directory]), die ins Netz gehören.
///
/// Ghosts zählen nur vom eigenen Server (fremde gehören zu fremden Bridges);
/// nie man selbst, nie Bridge-Bots, nie Claude-Code-Sitzungen. Bei Mail gilt
/// jede Adresse nur einmal, ob als Ghost oder roh.
List<GroupCandidate> groupCandidates(
  ChatNetwork network,
  List<ContactPerson> people, {
  required String ownUserId,
  Iterable<Profile> directory = const [],
  String? Function(ContactPerson person)? whatsAppDigits,
  String typedAddress = '',
}) {
  final domain = ownUserId.domain;
  final mail = network == ChatNetwork.email;
  bool fits(String userId) {
    if (mail && isEmailAddress(userId)) return true;
    return userId != ownUserId &&
        !network.isSessionNetwork &&
        !isBridgeBot(userId) &&
        ChatNetwork.ofUserId(userId) == network &&
        (network == ChatNetwork.matrix || userId.domain == domain);
  }

  // Bei Mail ist die Adresse der Schlüssel, nicht die Matrix-ID.
  String key(String userId) =>
      mail ? (emailOfGhost(userId) ?? userId.trim().toLowerCase()) : userId;

  final seen = <String>{};
  final result = <GroupCandidate>[];
  void add(GroupCandidate candidate) {
    if (fits(candidate.userId) && seen.add(key(candidate.userId))) {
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
    if (mail) {
      for (final address in person.emailsWithoutChat) {
        add(
          GroupCandidate(
            userId: address,
            name: person.name,
            detail: address,
            avatarUrl: person.avatarUrl,
            person: person,
          ),
        );
      }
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
  final typed = typedAddress.trim().toLowerCase();
  if (mail && isEmailAddress(typed)) {
    add(GroupCandidate(userId: typed, name: typed));
  }
  return result;
}

/// Länge wie in Go (`len` zählt UTF-8-Bytes): so prüft die Bridge.
int _goLength(String value) => utf8.encode(value).length;

/// Was am Formular noch fehlt, als Satz; null, wenn die Bridge es annehmen
/// sollte. Dieselben Regeln wie `provisionutil.CreateGroup`.
String? groupInputProblem(
  L10n l10n,
  BridgeGroupType type, {
  required int participants,
  String name = '',
  String topic = '',
  String username = '',
}) {
  final p = type.participants;
  if (participants < p.minLength) {
    return l10n.newGroupPickAtLeast(p.minLength);
  }
  if (p.maxLength > 0 && participants > p.maxLength) {
    return l10n.newGroupAtMostPeople(p.maxLength);
  }
  String? field(GroupFieldCapability f, String value, String label) {
    if (!f.allowed && !f.required) return null;
    final v = value.trim();
    if (v.isEmpty) return f.required ? l10n.newGroupFieldMissing(label) : null;
    final length = _goLength(v);
    if (length < f.minLength) {
      return l10n.newGroupFieldTooShort(label, f.minLength);
    }
    if (f.maxLength > 0 && length > f.maxLength) {
      return l10n.newGroupFieldTooLong(label, f.maxLength);
    }
    return null;
  }

  return field(type.name, name, l10n.name) ??
      field(type.topic, topic, l10n.newGroupFieldDescription) ??
      field(type.username, username, l10n.newGroupFieldUsername);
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
  // Mail: ausgewählt als rohe Adresse, zurück kommt der Ghost.
  final address = userId == null ? null : emailOfGhost(userId);
  if (address != null && names[address] != null) return names[address]!;
  final dm = failed.dmRoomId;
  final fromRoom = dm == null ? null : roomName?.call(dm);
  if (fromRoom != null && fromRoom.isNotEmpty) return fromRoom;
  return userId ?? failed.networkUserId;
}

/// Warum jemand nicht in der Gruppe ist, in der Sprache der App.
String failedParticipantReason(L10n l10n, FailedGroupParticipant failed) {
  if (failed.inviteContent != null) {
    return l10n.newGroupFailedPrivacyInvite;
  }
  final reason = failed.reason;
  if (reason == 'error 403') {
    return l10n.newGroupFailedPrivacy;
  }
  return reason.isEmpty
      ? l10n.newGroupFailedRejected
      : l10n.newGroupFailedRejectedReason(reason);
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

/// Dieselbe Person: dasselbe Objekt, derselbe Adressbuch-Eintrag oder ein
/// gemeinsamer Chat-Partner.
bool samePerson(ContactPerson a, ContactPerson b) =>
    identical(a, b) ||
    (a.entry != null && a.entry!.id == b.entry?.id) ||
    a.chats.any((c) => b.chats.any((d) => d.userId == c.userId));

/// Messenger (Gruppe): nach einem Wechsel des Kanals. Wer aus [selected]
/// auch im neuen Netz unter [candidates] steht (gleiche ID oder dieselbe
/// Person), bleibt, und zwar mit seiner Identität im neuen Netz; die
/// anderen fallen raus (Wunsch von Denny, 16.12.2026).
({List<GroupCandidate> kept, List<GroupCandidate> dropped}) keepReachable(
  List<GroupCandidate> selected,
  List<GroupCandidate> candidates,
) {
  final kept = <GroupCandidate>[];
  final dropped = <GroupCandidate>[];
  for (final user in selected) {
    final person = user.person;
    final match = candidates.firstWhereOrNull(
      (c) =>
          c.userId == user.userId ||
          (person != null && c.person != null && samePerson(person, c.person!)),
    );
    if (match == null) {
      dropped.add(user);
    } else if (!kept.contains(match)) {
      kept.add(match);
    }
  }
  return (kept: kept, dropped: dropped);
}
