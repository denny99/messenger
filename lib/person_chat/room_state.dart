import 'package:collection/collection.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:matrix/matrix.dart';

/// Zustand des gewählten Raums im Personen-Chat, der statt oder über dem
/// Eingabefeld eine Leiste braucht (wie im früheren Einzelchat
/// lib/pages/chat/chat_view.dart).
enum RoomStateBanner {
  /// Nichts Besonderes: Eingabefeld wie immer.
  none,

  /// Einladung: annehmen oder ablehnen (und blockieren).
  invite,

  /// Verlassen oder ausgeschlossen: nur lesen.
  archived,

  /// Durch einen neuen Raum ersetzt (Tombstone): in den neuen wechseln.
  upgraded,

  /// Einzelchat, den das Gegenüber verlassen hat: verlassen oder neu
  /// einladen.
  abandonedDm,
}

/// Welche Leiste [room] braucht. Einladung und Archiv gehen vor dem Ersatz,
/// weil man in einem nicht beigetretenen Raum nicht wechseln kann.
RoomStateBanner roomStateBannerOf(Room room) {
  switch (room.membership) {
    case Membership.invite:
      return RoomStateBanner.invite;
    case Membership.leave:
    case Membership.ban:
      return RoomStateBanner.archived;
    case Membership.join:
    case Membership.knock:
      break;
  }
  if (room.isExtinct) return RoomStateBanner.upgraded;
  if (room.isAbandonedDMRoom) return RoomStateBanner.abandonedDm;
  return RoomStateBanner.none;
}

/// Ob die Leiste das Eingabefeld ersetzt. Bei Einladung und Archiv kann man
/// nie schreiben; bei einem ersetzten oder verlassenen Einzelchat nur dann
/// nicht, wenn er der einzige Raum ist; sonst bleibt das Eingabefeld (mit
/// Kanal-Knopf) unter der Leiste, damit man in ein anderes Netz wechseln kann.
bool roomStateHidesComposer(RoomStateBanner banner, {required bool onlyRoom}) =>
    switch (banner) {
      RoomStateBanner.none => false,
      RoomStateBanner.invite || RoomStateBanner.archived => true,
      RoomStateBanner.upgraded || RoomStateBanner.abandonedDm => onlyRoom,
    };

/// Ein offener Thread im Personen-Chat: sein Raum und die Wurzelnachricht.
class PersonChatThread {
  final String roomId;
  final String rootEventId;

  const PersonChatThread(this.roomId, this.rootEventId);

  @override
  bool operator ==(Object other) =>
      other is PersonChatThread &&
      other.roomId == roomId &&
      other.rootEventId == rootEventId;

  @override
  int get hashCode => Object.hash(roomId, rootEventId);
}

/// Die sichtbaren Ereignisse eines Raums für den gemischten Verlauf: ohne
/// Thread die Hauptzeitleiste (Thread-Antworten stehen nur als „n Antworten“
/// an ihrer Wurzel), im Thread nur dessen Wurzel und Antworten, und aus
/// anderen Räumen nichts.
List<Event> personChatVisibleEvents(
  String roomId,
  List<Event> events,
  PersonChatThread? thread,
) {
  if (thread == null) return events.filterByVisibleInGui();
  if (thread.roomId != roomId) return const [];
  return events.filterByVisibleInGui(threadId: thread.rootEventId);
}

/// Die neueste Nachricht im Thread, für `threadLastEventId` beim Senden
/// (Rückfall für Clients ohne Threads); ohne Antworten die Wurzel selbst.
String? threadLastEventIdOf(List<Event> events, String rootEventId) =>
    events.filterByVisibleInGui(threadId: rootEventId).firstOrNull?.eventId;

/// Der Raum, dessen Details die dritte Spalte zeigt: der gewählte, sonst der
/// Kanal; nur beigetretene Räume (die Details brauchen den Raum im Client),
/// und nur, wenn die Spalte eingeschaltet ist.
Room? detailsColumnRoom({
  required bool shown,
  required Room? chosen,
  required Room? channel,
}) {
  if (!shown) return null;
  final room = chosen ?? channel;
  if (room == null || room.membership != Membership.join) return null;
  return room;
}
