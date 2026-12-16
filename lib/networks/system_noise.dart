import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:matrix/matrix.dart';

/// Messenger: Systemereignisse, die eine Bridge oder der Server von selbst
/// erzeugen und die für den Nutzer keine Rolle spielen („Mail bridge bot hat
/// den Chat erstellt“, „SIGNAL IDUNA hat die Einladung angenommen“).
///
/// Sie erscheinen nirgends: `isVisibleInGui` (filtered_timeline_extension.dart)
/// filtert sie immer, unabhängig von den Einstellungen; damit fehlen sie im
/// Verlauf (Personen-Chat und FluffyChat-Chat), in
/// den zusammengeklappten „Weiteren Ereignissen“ und bei der Lesemarke. Als
/// Vorschau der Chatliste taugen Statusereignisse ohnehin nicht
/// (`Client.roomPreviewLastEvents`, `StaleLastEvents.previewKind`).
///
/// Die Regel:
/// - Verwaltung ([adminStateTypes]): immer versteckt.
/// - Name, Bild, Thema des Raums: versteckt, wenn der Bridge-Bot sie setzt
///   (Abgleich); setzt sie eine Person (bei Bridges ihr Ghost), sichtbar.
/// - Mitgliedschaften:
///   - Bridge-Bot betroffen: immer versteckt.
///   - Einladen, Beitreten und Profil ändern: versteckt, wenn der Bot sie
///     auslöst, man selbst betroffen ist, im Einzelchat, beim Anlegen des
///     Raums ([roomSetupWindow] nach `m.room.create`), wenn der Bot
///     eingeladen hatte, beim Beitritt eines Ghosts (den tritt immer die
///     Bridge bei; hat eine Person ihn hinzugefügt, zeigt das ihre
///     Einladung) und beim ersten Setzen von Name oder Bild.
///   - Verlassen, Entfernen, Sperren, Einladung ablehnen usw.: sichtbar.
/// - Alles andere (Nachrichten, Anrufe, Umfragen, angeheftete Nachrichten):
///   sichtbar.
extension SystemNoiseExtension on Event {
  /// Ob dieses Ereignis automatisches Rauschen von Bridge oder Server ist.
  bool get isSystemNoise {
    if (adminStateTypes.contains(type)) return true;
    if (roomProfileStateTypes.contains(type)) return isBridgeBot(senderId);
    if (type == EventTypes.RoomMember) return _isMembershipNoise;
    return false;
  }

  bool get _isMembershipNoise {
    final target = stateKey;
    if (target == null) return false;
    if (isBridgeBot(target)) return true;
    final change = roomMemberChangeType;
    if (change == RoomMemberChangeType.other) return true;
    if (!_quietMemberChanges.contains(change)) return false;
    if (isBridgeBot(senderId)) return true;
    if (target == room.client.userID) return true;
    if (room.isDirectChat || directChatPartner(room) != null) return true;
    if (_duringRoomSetup) return true;
    switch (change) {
      case RoomMemberChangeType.displayname:
        return _setFirstTime('displayname');
      case RoomMemberChangeType.avatar:
        return _setFirstTime('avatar_url');
      case RoomMemberChangeType.invite:
        return false;
      default:
        final inviter = unsigned?.tryGet<String>('prev_sender');
        if (inviter != null && isBridgeBot(inviter)) return true;
        return ChatNetwork.ofUserId(target) != ChatNetwork.matrix;
    }
  }

  /// Ob das Ereignis kurz nach dem Anlegen des Raums kam: die erste Welle
  /// von Einladungen und Beitritten, die Bridge oder Ersteller auslösen.
  bool get _duringRoomSetup {
    final create = room.getState(EventTypes.RoomCreate);
    if (create is! Event) return false;
    return originServerTs.difference(create.originServerTs) < roomSetupWindow;
  }

  /// Ob [key] im Profil vorher leer war: Die Bridge hat Name oder Bild des
  /// Ghosts nachgetragen, niemand hat etwas geändert.
  bool _setFirstTime(String key) =>
      (prevContent?.tryGet<String>(key) ?? '').isEmpty;
}

/// Verwaltungsereignisse, die immer versteckt sind: Server und Bridges setzen
/// sie beim Anlegen und Abgleichen der Räume.
const adminStateTypes = {
  EventTypes.RoomCreate,
  EventTypes.RoomPowerLevels,
  EventTypes.RoomJoinRules,
  EventTypes.HistoryVisibility,
  EventTypes.GuestAccess,
  EventTypes.Encryption,
  EventTypes.RoomCanonicalAlias,
  EventTypes.RoomAliases,
  EventTypes.SpaceParent,
  EventTypes.SpaceChild,
  'm.room.server_acl',
  'm.bridge',
  'uk.half-shot.bridge',
  'com.beeper.room_features',
};

/// Name, Bild und Thema des Raums: versteckt nur, wenn der Bridge-Bot sie
/// setzt.
const roomProfileStateTypes = {
  EventTypes.RoomName,
  EventTypes.RoomAvatar,
  EventTypes.RoomTopic,
};

/// So lange nach `m.room.create` gelten Einladungen, Beitritte und
/// Profiländerungen als Anlegen des Raums.
const roomSetupWindow = Duration(minutes: 5);

/// Mitgliedschaften, die nur sichtbar sind, wenn eine Person sie auslöst;
/// Verlassen, Entfernen, Sperren & Co. bleiben immer sichtbar.
const _quietMemberChanges = {
  RoomMemberChangeType.invite,
  RoomMemberChangeType.join,
  RoomMemberChangeType.acceptInvite,
  RoomMemberChangeType.displayname,
  RoomMemberChangeType.avatar,
};
