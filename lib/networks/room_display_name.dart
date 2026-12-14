import 'package:matrix/matrix.dart';

/// Die Bots der Bridges (mautrix u. a.). Sie sitzen in verschlüsselten Räumen
/// mit drin und tauchten sonst in zusammengesetzten Raumnamen auf
/// („Gruppe mit Google Chat bridge bot, …“).
final _bridgeBot = RegExp(
  r'^@(whatsapp|signal|discord|googlechat|telegram|meta|instagram|'
  r'facebook|slack|gmessages|gvoice|linkedin|twitter|bluesky|email|zuhause)bot:',
);

bool isBridgeBot(String userId) => _bridgeBot.hasMatch(userId);

/// Der Steuer-Chat mit dem Bot einer Bridge: außer einem selbst nur Bots,
/// keine Ghosts. Die Chatliste zeigt ihn nur, wenn darin etwas ungelesen ist.
bool isBridgeBotChat(Room room) {
  if (room.isSpace) return false;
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
  String getDisplayNameWithoutBots([
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  ]) => withoutNetworkSuffix(_displayNameWithoutBots(i18n));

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
          (id) =>
              unsafeGetUserFromMemoryOrFallback(id).calcDisplayname(i18n: i18n),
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
  /// [User.calcDisplayname] ohne Netz-Endung.
  String calcCleanDisplayname() => withoutNetworkSuffix(calcDisplayname());
}
