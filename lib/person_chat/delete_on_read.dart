import 'package:matrix/matrix.dart';

/// „Einmal lesen, dann löschen“: reine Logik ohne Client-Zugriff.
///
/// Eine so markierte Nachricht trägt im Inhalt [deleteOnReadContentKey]. Die
/// offenen Nachrichten stehen in den Account-Daten [deleteOnReadAccountDataType]
/// (alle Geräte des Kontos sehen sie und jedes laufende Gerät kann löschen).
/// Sobald eine Lesebestätigung des Gegenübers die Nachricht abdeckt, nimmt
/// `DeleteOnReadWatcher` sie per Redaction zurück; die mautrix-Bridges machen
/// daraus „Für alle löschen“.
const deleteOnReadContentKey = 'com.deltastone.delete_on_read';

/// Typ der globalen Account-Daten mit den offenen Nachrichten.
const deleteOnReadAccountDataType = 'com.deltastone.delete_on_read';

/// Ob [content] eine „Nach dem Lesen löschen“-Nachricht ist.
bool isDeleteOnReadContent(Map<String, Object?> content) =>
    content[deleteOnReadContentKey] == true;

/// Die offenen Nachrichten: Raum → Event-ID → Sendezeit (ms seit Epoch).
///
/// JSON: `{"rooms": {"!raum": {"$event": 1734000000000}}}`. Unbrauchbare
/// Einträge fallen beim Lesen weg. Unveränderlich; Änderungen geben eine neue
/// Liste zurück.
class DeleteOnReadList {
  final Map<String, Map<String, int>> rooms;

  const DeleteOnReadList._(this.rooms);

  static const empty = DeleteOnReadList._({});

  factory DeleteOnReadList.fromJson(Map<String, Object?>? json) {
    final raw = json?['rooms'];
    if (raw is! Map) return empty;
    final rooms = <String, Map<String, int>>{};
    for (final entry in raw.entries) {
      final roomId = entry.key;
      final events = entry.value;
      if (roomId is! String || events is! Map) continue;
      final parsed = <String, int>{
        for (final e in events.entries)
          if (e.key is String && e.value is int)
            e.key as String: e.value as int,
      };
      if (parsed.isNotEmpty) rooms[roomId] = parsed;
    }
    return DeleteOnReadList._(rooms);
  }

  Map<String, Object?> toJson() => {
    'rooms': {
      for (final entry in rooms.entries) entry.key: Map.of(entry.value),
    },
  };

  bool get isEmpty => rooms.isEmpty;

  bool contains(String roomId, String eventId) =>
      rooms[roomId]?.containsKey(eventId) ?? false;

  Map<String, int> eventsIn(String roomId) => rooms[roomId] ?? const {};

  DeleteOnReadList withAdded(String roomId, String eventId, int sentTs) {
    if (rooms[roomId]?[eventId] == sentTs) return this;
    return DeleteOnReadList._({
      ...rooms,
      roomId: {...?rooms[roomId], eventId: sentTs},
    });
  }

  DeleteOnReadList withRemoved(String roomId, Iterable<String> eventIds) {
    final events = rooms[roomId];
    if (events == null) return this;
    final rest = Map.of(events)..removeWhere((id, _) => eventIds.contains(id));
    if (rest.length == events.length) return this;
    return DeleteOnReadList._(
      {...rooms, roomId: rest}..removeWhere((_, events) => events.isEmpty),
    );
  }
}

/// Eine Lesebestätigung eines anderen Mitglieds: auf welches Event sie zeigt
/// und (wenn bekannt) wann dieses Event gesendet wurde.
class ReadReceiptMark {
  final String userId;
  final String eventId;

  /// `originServerTs` des Events, auf das die Bestätigung zeigt; null, wenn
  /// das Event nicht gefunden wurde.
  final int? eventTs;

  const ReadReceiptMark({
    required this.userId,
    required this.eventId,
    required this.eventTs,
  });
}

/// Welche der offenen Nachrichten [pending] (Event-ID → Sendezeit) gelesen
/// sind: eine Bestätigung von jemand anderem als [ownUserId] (und nicht von
/// einem, den [ignoreUser] ausschließt, z. B. Bridge-Bots) zeigt auf die
/// Nachricht selbst oder auf ein Event, das nicht vor ihr gesendet wurde
/// (Lesebestätigungen gelten für alles bis einschließlich ihres Events).
///
/// Bewusst nicht die Zeit der Bestätigung selbst: eine späte Bestätigung für
/// eine ältere Nachricht würde sonst zu früh löschen.
Set<String> dueDeleteOnReadEvents({
  required Map<String, int> pending,
  required Iterable<ReadReceiptMark> receipts,
  required String ownUserId,
  bool Function(String userId)? ignoreUser,
}) {
  final others = receipts
      .where(
        (r) => r.userId != ownUserId && !(ignoreUser?.call(r.userId) ?? false),
      )
      .toList();
  if (others.isEmpty) return {};
  return {
    for (final entry in pending.entries)
      if (others.any(
        (r) =>
            r.eventId == entry.key ||
            (r.eventTs != null && r.eventTs! >= entry.value),
      ))
        entry.key,
  };
}

/// Die Lesebestätigungen anderer aus [state] (global und Hauptzeitleiste);
/// [eventTs] löst die Event-IDs in Sendezeiten auf (siehe
/// [receiptEventIdsOf]).
List<ReadReceiptMark> receiptMarksOf(
  LatestReceiptState state,
  int? Function(String eventId) eventTs,
) => [
  for (final timeline in [state.global, ?state.mainThread])
    for (final entry in timeline.otherUsers.entries)
      ReadReceiptMark(
        userId: entry.key,
        eventId: entry.value.eventId,
        eventTs: eventTs(entry.value.eventId),
      ),
];

/// Die Events, auf die Bestätigungen anderer in [state] zeigen.
Set<String> receiptEventIdsOf(LatestReceiptState state) => {
  for (final timeline in [state.global, ?state.mainThread])
    for (final data in timeline.otherUsers.values) data.eventId,
};
