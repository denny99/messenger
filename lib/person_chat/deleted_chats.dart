import 'package:matrix/matrix.dart';

/// Messenger: Räume, die „Chat löschen“ geleert hat.
///
/// Löschen verlässt und vergisst den Raum; seine Nachrichten bleiben aber auf
/// dem Server. Holt eine Bridge den Nutzer später in denselben Raum zurück
/// (die Mail-Bridge bei einer neuen Mail im Thread, WhatsApp und Signal bei
/// einer neuen Nachricht), stünde der alte Verlauf wieder da. Deshalb merkt
/// sich die App je Raum, bis wann er geleert ist, und zeigt danach nur, was
/// später kam. Die Account-Daten gelten auf allen Geräten.
///
/// Inhalt: Raum-ID → Zeitpunkt in ms (Serverzeit der letzten Nachricht beim
/// Löschen), einschließlich.
const deletedChatsAccountDataType = 'com.deltastone.deleted_chats';

/// Höchstens so viele Räume; die am längsten gelöschten fallen heraus.
const deletedChatsMaxEntries = 500;

/// Bis wann [room] geleert ist, oder null, wenn er nie gelöscht wurde.
DateTime? chatClearedAt(Room room) => clearedAtIn(
  room.client.accountData[deletedChatsAccountDataType]?.content,
  room.id,
);

/// [chatClearedAt] aus dem Inhalt der Account-Daten.
DateTime? clearedAtIn(Map<String, Object?>? content, String roomId) {
  final ms = content?[roomId];
  return ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
}

/// Ob [event] vor dem Löschen seines Raums lag und verborgen bleibt.
bool isClearedEvent(Event event, DateTime? clearedAt) =>
    clearedAt != null && !event.originServerTs.isAfter(clearedAt);

/// Ob eine Zeitleiste, deren älteste geladene Nachricht [oldest] ist, schon
/// bis zum Löschen zurückreicht: weiter zurück gibt es nichts zu zeigen.
bool reachedClear(DateTime? oldest, DateTime? clearedAt) =>
    clearedAt != null && oldest != null && !oldest.isAfter(clearedAt);

/// Der Zeitpunkt, bis zu dem [room] beim Löschen geleert wird: die letzte
/// Nachricht nach Serverzeit, ohne Nachricht die Uhr des Geräts.
DateTime clearPointOf(Room room) =>
    room.lastEvent?.originServerTs ?? DateTime.now();

/// [content] mit den neuen Einträgen [entries] (Raum-ID → ms). Ein schon
/// gelöschter Raum behält den späteren Zeitpunkt; über [max] Einträge fallen
/// die ältesten heraus.
Map<String, Object?> withDeletedChats(
  Map<String, Object?>? content,
  Map<String, int> entries, {
  int max = deletedChatsMaxEntries,
}) {
  final merged = <String, int>{
    for (final e in (content ?? const {}).entries)
      if (e.value is int) e.key: e.value as int,
  };
  entries.forEach((roomId, ms) {
    final old = merged[roomId];
    merged[roomId] = old == null || ms > old ? ms : old;
  });
  if (merged.length <= max) return merged;
  final newest = merged.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return {for (final e in newest.take(max)) e.key: e.value};
}

/// Merkt [rooms] als geleert, je Konto in einem Schreibvorgang. Läuft vor dem
/// Verlassen, damit eine sofortige Rückkehr in den Raum den Eintrag schon
/// vorfindet.
Future<void> markChatsDeleted(Iterable<Room> rooms) async {
  final byClient = <Client, Map<String, int>>{};
  for (final room in rooms) {
    (byClient[room.client] ??= {})[room.id] = clearPointOf(
      room,
    ).millisecondsSinceEpoch;
  }
  for (final MapEntry(key: client, value: entries) in byClient.entries) {
    final userId = client.userID;
    if (userId == null) continue;
    await client.setAccountData(
      userId,
      deletedChatsAccountDataType,
      withDeletedChats(
        client.accountData[deletedChatsAccountDataType]?.content,
        entries,
      ),
    );
  }
}
