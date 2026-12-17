import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_names.dart';
import 'package:fluffychat/networks/teamspeak_join_button.dart';
import 'package:matrix/matrix.dart';

/// Die Bots der Bridges (mautrix u. a.). Sie sitzen in verschlüsselten Räumen
/// mit drin und tauchten sonst in zusammengesetzten Raumnamen auf
/// („Gruppe mit Google Chat bridge bot, …“).
final _bridgeBot = RegExp(
  r'^@(whatsapp|signal|discord|googlechat|telegram|steam|meta|instagram|'
  r'facebook|slack|gmessages|gvoice|linkedin|twitter|bluesky|email|zuhause|'
  r'teamspeak|claudecode)bot:',
);

bool isBridgeBot(String userId) => _bridgeBot.hasMatch(userId);

/// Kanal- oder Server-Chat der TeamSpeak-Bridge: eine Gruppe, auch wenn erst
/// ein TS-Nutzer oder noch niemand außer einem selbst darin schrieb.
bool isTeamSpeakChannel(Room room) =>
    room.getState(teamspeakChannelStateType) != null;

/// Der Steuer-Chat mit dem Bot einer Bridge: außer einem selbst nur Bots,
/// keine Ghosts. Die Chatliste zeigt ihn nur, wenn darin etwas ungelesen ist.
bool isBridgeBotChat(Room room) {
  if (room.isSpace) return false;
  if (isTeamSpeakChannel(room)) return false;
  final direct = room.directChatMatrixID;
  if (direct != null) return isBridgeBot(direct);
  final me = room.client.userID;
  final others = (room.summary.mHeroes ?? const <String>[])
      .where((id) => id.isNotEmpty && id != me)
      .toList();
  final joined = room.summary.mJoinedMemberCount ?? 0;
  return others.isNotEmpty &&
      others.every(isBridgeBot) &&
      joined <= others.length + 1;
}

extension RoomDisplayNameWithoutBots on Room {
  /// Wie [Room.getLocalizedDisplayname], lässt aber die Bots der Bridges weg,
  /// wenn der Raum keinen eigenen Namen hat und der Name aus den Mitgliedern
  /// zusammengesetzt wird.
  /// Ohne die Netz-Endungen der Bridges (siehe [withoutNetworkSuffix]).
  /// Selbst umbenannte Gruppen und Kontakte (Einzelchats) heißen so.
  String getDisplayNameWithoutBots([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => _customName ?? getNetworkDisplayName(i18n);

  /// Wie [getDisplayNameWithoutBots], aber ohne eigene Namen.
  String getNetworkDisplayName([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => withoutNetworkSuffix(_displayNameWithoutBots(i18n));

  String? get _customName {
    final names = ContactNames.of(client).names;
    if (names.isEmpty) return null;
    final own = names[id];
    if (own != null) return own;
    final partner = directChatPartner(this);
    return partner == null ? null : names[partner];
  }

  String _displayNameWithoutBots(MatrixLocalizations i18n) {
    final heroes = summary.mHeroes;
    if (name.isNotEmpty ||
        canonicalAlias.isNotEmpty ||
        heroes == null ||
        !heroes.any(isBridgeBot)) {
      return getLocalizedDisplayname(i18n);
    }
    final others = heroes
        .where((id) => id.isNotEmpty && id != client.userID && !isBridgeBot(id))
        .toList();
    if (others.isEmpty) return getLocalizedDisplayname(i18n);
    final names = others
        .map(
          (id) => unsafeGetUserFromMemoryOrFallback(
            UserId(id),
          ).calcDisplayname(i18n: i18n),
        )
        .join(', ');
    if (isAbandonedDMRoom) return i18n.wasDirectChatDisplayName(names);
    // Ein Gegenüber plus Bot ist in der Sache ein Einzelchat.
    if (isDirectChat || others.length == 1) return names;
    return i18n.groupWith(names);
  }
}

/// Ob ein Raum zur Mail-Bridge gehört: ein Mail-Verlauf (Ghosts `@email_…`)
/// oder der Raum mit dem Bot `@emailbot`. Für den Filter „E-Mails“.
bool isEmailRoom(Room room) {
  bool isMail(String id) =>
      id.startsWith('@email_') || id.startsWith('@emailbot:');
  final partner = room.directChatMatrixID;
  if (partner != null && isMail(partner)) return true;
  if ((room.summary.mHeroes ?? const []).any(isMail)) return true;
  return room.getParticipants().any((u) => isMail(u.id));
}

/// Ein Mail-Chat mit Menschen (nicht der Raum mit dem Bot `@emailbot`).
bool isEmailConversation(Room room) {
  if (room.directChatMatrixID?.startsWith('@emailbot:') ?? false) return false;
  return isEmailRoom(room);
}

/// Die Endungen, die die Bridges früher an Namen hängten („Laura (WA)“,
/// „Paul (Signal)“, „… (Google Chat)“, „… (Discord)“). Die Vorlagen sind
/// geändert, aber die Bridges schreiben einen Namen erst neu, wenn neue
/// Profildaten kommen; bis dahin nimmt die App sie aus der Anzeige. Das Netz
/// zeigt das Logo am Avatar.
final _networkSuffix = RegExp(
  r' \((?:WA|Signal|Discord|Google Chat)\)(?=$|[\s,:;.!?)])',
);

/// [text] (ein Name oder eine Vorschau mit Namen) ohne Netz-Endungen.
String withoutNetworkSuffix(String text) => text.replaceAll(_networkSuffix, '');

extension UserDisplayNameWithoutNetwork on User {
  /// Der selbst vergebene Name, sonst [User.calcDisplayname] ohne Netz-Endung.
  String calcCleanDisplayname({
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) =>
      ContactNames.of(room.client).names[id] ??
      withoutNetworkSuffix(calcDisplayname(i18n: i18n));
}

/// Ob jemand anderes als man selbst (und kein Bot einer Bridge) [event]
/// gelesen hat: eine Lesebestätigung, die nach der Nachricht kam. Die
/// Bridges setzen sie für das Gegenüber, wenn es im Netz gelesen hat.
bool isReadByOthers(Event event) {
  final room = event.room;
  final me = room.client.userID;
  final sent = event.originServerTs.millisecondsSinceEpoch;
  final receipts = room.receiptState;
  for (final timeline in [receipts.global, ?receipts.mainThread]) {
    for (final entry in timeline.otherUsers.entries) {
      if (entry.key == me || isBridgeBot(entry.key)) continue;
      if (entry.value.eventId == event.eventId || entry.value.ts >= sent) {
        return true;
      }
    }
  }
  return false;
}
