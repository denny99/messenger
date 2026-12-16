import 'package:fluffychat/utils/matrix_sdk_extensions/read_marker_extension.dart';
import 'package:matrix/matrix.dart';

/// Messenger: Räume, die „Chat löschen“ oder „Chat leeren“ geleert hat.
///
/// Löschen verlässt und vergisst den Raum; seine Nachrichten bleiben aber auf
/// dem Server. Holt eine Bridge den Nutzer später in denselben Raum zurück
/// (die Mail-Bridge bei einer neuen Mail im Thread, WhatsApp und Signal bei
/// einer neuen Nachricht), stünde der alte Verlauf wieder da. Deshalb merkt
/// sich die App je Raum, bis wann er geleert ist, und zeigt danach nur, was
/// später kam. Die Account-Daten gelten auf allen Geräten.
///
/// „Chat leeren“ ([clearChatHistory]) schreibt denselben Eintrag, bleibt
/// aber im Raum: Der Verlauf verschwindet nur in der App, auf allen eigenen
/// Geräten. Auf dem Server und für die anderen bleibt alles stehen (über eine
/// Bridge würde Löschen auch beim Gegenüber löschen). Neue Nachrichten
/// erscheinen danach wie immer. Nur bei Mail-Chats legt die Mail-Bridge
/// danach die Mails bis zum Zeitpunkt in den Papierkorb des Postfachs
/// (`trashClearedMails` in chat_removal.dart). Verborgen ist ein geleertes Ereignis überall,
/// wo `isVisibleInGui` filtert, in der Vorschau der Chatliste
/// ([ClearedEventExtension.isCleared]), in der Suche ([withoutCleared]) und
/// in den Medien der Person; das Nachladen hört am Zeitpunkt auf
/// ([reachedClear]).
///
/// Inhalt: Raum-ID → Zeitpunkt in ms (Serverzeit der letzten Nachricht beim
/// Löschen oder Leeren), einschließlich.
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
    await _writeDeletedChats(
      client,
      withDeletedChats(
        client.accountData[deletedChatsAccountDataType]?.content,
        entries,
      ),
    );
  }
}

/// Schreibt [content] in die Account-Daten und gleich auch in die lokale
/// Kopie, damit Verlauf und Chatliste nicht auf den nächsten Sync warten.
Future<void> _writeDeletedChats(
  Client client,
  Map<String, Object?> content,
) async {
  final userId = client.userID;
  if (userId == null) return;
  await client.setAccountData(userId, deletedChatsAccountDataType, content);
  client.accountData[deletedChatsAccountDataType] = BasicEvent(
    type: deletedChatsAccountDataType,
    content: content,
  );
}

/// Messenger (Chat leeren): ob das Ereignis vor dem Leeren oder Löschen
/// seines Raums lag und deshalb nirgends mehr erscheint.
extension ClearedEventExtension on Event {
  bool get isCleared => isClearedEvent(this, chatClearedAt(room));
}

/// Treffer von [Room.searchEvents] in [room] ohne die geleerten; erreicht die
/// Suche den Zeitpunkt des Leerens, endet sie (kein `nextBatch` mehr).
({List<Event> events, String? nextBatch, DateTime? searchedUntil})
withoutCleared(
  Room room,
  ({List<Event> events, String? nextBatch, DateTime? searchedUntil}) result,
) {
  final clearedAt = chatClearedAt(room);
  if (clearedAt == null) return result;
  return (
    events: [
      for (final e in result.events)
        if (!isClearedEvent(e, clearedAt)) e,
    ],
    nextBatch: reachedClear(result.searchedUntil, clearedAt)
        ? null
        : result.nextBatch,
    searchedUntil: result.searchedUntil,
  );
}

/// Der Zeitpunkt, bis zu dem „Chat leeren“ [room] leert: das neueste schon
/// beim Server angekommene Ereignis aus [newestFirst] (die geladene
/// Zeitleiste), mindestens die Vorschau der Chatliste. Die Vorschau allein
/// reicht nicht, sie überspringt Bearbeitungen und Versteckte
/// (StaleLastEvents) und kennt keine Statusmeldungen.
DateTime clearPointIn(Room room, Iterable<Event> newestFirst) {
  final newest = newestFirst
      .where((e) => e.status.isSynced)
      .firstOrNull
      ?.originServerTs;
  final preview = room.lastEvent?.originServerTs;
  if (newest == null) return preview ?? DateTime.now();
  if (preview == null) return newest;
  return newest.isAfter(preview) ? newest : preview;
}

/// [content] mit genau diesen Einträgen [entries] (Raum-ID → ms, null
/// entfernt den Eintrag); für „Rückgängig“ nach dem Leeren.
Map<String, Object?> withRestoredChats(
  Map<String, Object?>? content,
  Map<String, int?> entries,
) {
  final restored = <String, Object?>{...?content};
  entries.forEach((roomId, ms) {
    if (ms == null) {
      restored.remove(roomId);
    } else {
      restored[roomId] = ms;
    }
  });
  return restored;
}

/// „Chat leeren“: verbirgt den bisherigen Verlauf von [rooms] auf allen
/// eigenen Geräten, ohne etwas zu löschen, und markiert ihn als gelesen.
/// Gibt die Zeitpunkte von vorher zurück (null: war nie geleert), für
/// [restoreClearedChats].
Future<Map<Room, int?>> clearChatHistory(Iterable<Room> rooms) async {
  final previous = <Room, int?>{};
  final byClient = <Client, Map<String, int>>{};
  for (final room in rooms) {
    previous[room] = chatClearedAt(room)?.millisecondsSinceEpoch;
    final timeline = await room.getTimeline();
    try {
      (byClient[room.client] ??= {})[room.id] = clearPointIn(
        room,
        timeline.events,
      ).millisecondsSinceEpoch;
      // Kein Zähler „ungelesen“ für Nachrichten, die keiner mehr sieht.
      await timeline.markAsRead();
    } finally {
      timeline.cancelSubscriptions();
    }
    if (room.markedUnread) await room.markUnread(false);
  }
  for (final MapEntry(key: client, value: entries) in byClient.entries) {
    await _writeDeletedChats(
      client,
      withDeletedChats(
        client.accountData[deletedChatsAccountDataType]?.content,
        entries,
      ),
    );
  }
  return previous;
}

/// Macht [clearChatHistory] rückgängig: setzt die Zeitpunkte von vorher
/// wieder ein, ein vorher nie geleerter Raum verliert seinen Eintrag. Die
/// Lesemarke bleibt, wo sie ist.
Future<void> restoreClearedChats(Map<Room, int?> previous) async {
  final byClient = <Client, Map<String, int?>>{};
  previous.forEach((room, ms) => (byClient[room.client] ??= {})[room.id] = ms);
  for (final MapEntry(key: client, value: entries) in byClient.entries) {
    await _writeDeletedChats(
      client,
      withRestoredChats(
        client.accountData[deletedChatsAccountDataType]?.content,
        entries,
      ),
    );
  }
}
