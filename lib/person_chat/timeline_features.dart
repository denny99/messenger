import 'package:matrix/matrix.dart';

/// Reine Logik des gemischten Verlaufs im Personen-Chat (ohne Widgets), damit
/// sie sich ohne Client testen lässt.

/// Welche Ereignisse der Personen-Chat zeigt (nach `filterByVisibleInGui`):
/// Nachrichten, Sticker, Umfragen, nicht entschlüsselbare Nachrichten
/// (`m.room.encrypted`, sonst wären sie unsichtbar) und Statusereignisse, die
/// als zusammengeklappte Gruppen erscheinen. Anrufsignale zeigt [Message]
/// ohnehin nicht.
bool isShownInPersonChat(Event event) => !event.type.startsWith('m.call.');

/// Zusammenklappen von Statusereignissen im gemischten Verlauf wie in
/// `chat_event_list.dart`: eine Folge von Statusereignissen (gleich aus
/// welchem Raum) zeigt nur das neueste, mit Knopf zum Aufklappen.
///
/// [newerIsState]/[olderIsState] beschreiben die Nachbarn im Verlauf.
({bool canExpand, bool isCollapsed}) collapseState({
  required bool isState,
  required bool? newerIsState,
  required bool? olderIsState,
  required bool expanded,
}) => (
  canExpand: isState && olderIsState == true && newerIsState != true,
  isCollapsed: isState && newerIsState == true && !expanded,
);

/// Ein Eintrag des gemischten Verlaufs für [unreadPosition]: Raum, Zeit und
/// ob er von einem selbst ist (eigene Nachrichten zählen nicht als ungelesen).
typedef UnreadItem = ({String roomId, DateTime time, bool own});

/// Wo die Linie „ungelesen“ im gemischten Verlauf steht.
class UnreadPosition {
  /// Index (neueste zuerst) der ältesten ungelesenen Nachricht über alle
  /// Räume; null, wenn nichts ungelesen ist.
  final int? oldestUnread;

  /// false, wenn in mindestens einem ungelesenen Raum die Lesemarke noch
  /// nicht im geladenen Verlauf liegt: die erste ungelesene Nachricht liegt
  /// dann weiter oben und muss erst nachgeladen werden.
  final bool complete;

  const UnreadPosition(this.oldestUnread, {required this.complete});

  /// Index des Eintrags, unter dem die Linie steht ([Message.displayReadMarker]
  /// zeichnet sie unter die Nachricht): der nächstältere nach der ältesten
  /// ungelesenen. null, wenn es keinen solchen geladenen Eintrag gibt.
  int? markerIndex(int length) {
    final oldest = oldestUnread;
    if (oldest == null || !complete) return null;
    final index = oldest + 1;
    return index < length ? index : null;
  }
}

/// Bestimmt die älteste ungelesene Nachricht im gemischten Verlauf.
///
/// [items] ist der Verlauf, neueste zuerst. [readUpTo] enthält je Raum mit
/// ungelesenen Nachrichten die Zeit der zuletzt gelesenen (`fullyRead`), oder
/// null, wenn diese noch nicht geladen ist (dann ist alles Geladene dieses
/// Raums ungelesen und [UnreadPosition.complete] false). Räume, die nicht in
/// [readUpTo] stehen, sind gelesen.
UnreadPosition unreadPosition(
  List<UnreadItem> items,
  Map<String, DateTime?> readUpTo,
) {
  int? oldest;
  var complete = true;
  for (final entry in readUpTo.entries) {
    if (entry.value == null) complete = false;
  }
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (item.own || !readUpTo.containsKey(item.roomId)) continue;
    final readTime = readUpTo[item.roomId];
    if (readTime == null || item.time.isAfter(readTime)) oldest = i;
  }
  return UnreadPosition(oldest, complete: complete);
}

/// Die neueste eigene Nachricht je Raum im Verlauf (neueste zuerst): unter ihr
/// steht die Zeile „gesehen von“.
Set<String> latestOwnEventIds(
  Iterable<({String roomId, String eventId, bool own, bool isState})> items,
) {
  final seenRooms = <String>{};
  final result = <String>{};
  for (final item in items) {
    if (!item.own || item.isState) continue;
    if (seenRooms.add(item.roomId)) result.add(item.eventId);
  }
  return result;
}

/// Ob [eventId] eine Ereignis-ID ist, zu der sich ein Kontext laden lässt.
bool isJumpableEventId(String eventId) =>
    eventId.startsWith('\$') && eventId.isValidMatrixIdStrict();
