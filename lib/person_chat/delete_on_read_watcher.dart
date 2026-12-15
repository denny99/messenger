import 'dart:async';

import 'package:fluffychat/networks/room_display_name.dart';
import 'package:matrix/matrix.dart';
// Die SDK-Funktion, die auch `Room.sendTextEvent` nutzt; sie ist nicht
// exportiert.
// ignore: implementation_imports
import 'package:matrix/src/utils/markdown.dart' show markdown;

import 'delete_on_read.dart';

/// Löscht „Nach dem Lesen löschen“-Nachrichten, sobald das Gegenüber sie
/// gelesen hat (siehe `delete_on_read.dart`).
///
/// Je Client einer ([DeleteOnReadWatcher.of]), gestartet in
/// `MatrixState._registerSubs`. Er
/// - nimmt eigene markierte Nachrichten aus dem Sync in die Account-Daten auf
///   (auch die von anderen Geräten und Anhänge, deren Event-ID der Sender
///   nicht direkt kennt),
/// - prüft nach jedem Sync mit neuen Lesebestätigungen oder geänderter Liste
///   (und einmal beim Start, für Bestätigungen aus der Zeit, als die App zu
///   war), ob eine Bestätigung eines anderen Mitglieds die Nachricht abdeckt,
/// - und nimmt sie dann per Redaction zurück; die Bridges löschen sie im Netz
///   für alle.
class DeleteOnReadWatcher {
  static final _watchers = Expando<DeleteOnReadWatcher>();

  static DeleteOnReadWatcher of(Client client) =>
      _watchers[client] ??= DeleteOnReadWatcher._(client);

  final Client client;

  DeleteOnReadWatcher._(this.client);

  StreamSubscription<Event>? _timelineSub;
  StreamSubscription<SyncUpdate>? _syncSub;
  bool _checking = false;
  bool _checkAgain = false;

  /// Ob nach dem Start schon ein Sync kam; der erste prüft immer (auch
  /// Bestätigungen, die ein anderer Prozess schon in die Datenbank gesynct
  /// hat).
  bool _synced = false;

  /// Sendezeiten der Events, auf die Bestätigungen zeigen (Cache für
  /// `getEventById`).
  final _eventTs = <String, int>{};

  /// Nachrichten, deren Redaction mit einem Netzfehler scheiterte: erst nach
  /// diesem Zeitpunkt wieder versuchen.
  final _retryAfter = <String, DateTime>{};

  Future<void> _writes = Future.value();

  void start() {
    _timelineSub ??= client.onTimelineEvent.stream.listen(_onTimelineEvent);
    _syncSub ??= client.onSync.stream.listen(_onSync);
    if (client.prevBatch != null) unawaited(check());
  }

  void stop() {
    _timelineSub?.cancel();
    _timelineSub = null;
    _syncSub?.cancel();
    _syncSub = null;
    _synced = false;
  }

  /// Der Stand aus den Account-Daten.
  DeleteOnReadList get list => DeleteOnReadList.fromJson(
    client.accountData[deleteOnReadAccountDataType]?.content,
  );

  /// Nimmt eine gesendete Nachricht auf (der Sender kennt die Event-ID von
  /// Text-Nachrichten direkt; alles andere kommt über den Sync).
  /// Mit [serverTime] (aus dem Sync) ersetzt die Zeit einen schon
  /// eingetragenen Wert, sonst bleibt ein vorhandener Eintrag.
  Future<void> track(
    Room room,
    String eventId,
    DateTime sent, {
    bool serverTime = false,
  }) => _update(
    (list) => !serverTime && list.contains(room.id, eventId)
        ? list
        : list.withAdded(room.id, eventId, sent.millisecondsSinceEpoch),
  );

  void _onTimelineEvent(Event event) {
    if (event.senderId != client.userID) return;
    if (event.redacted || !isDeleteOnReadContent(event.content)) return;
    if (!event.eventId.startsWith(r'$')) return; // noch lokales Echo
    // Auch wenn schon aufgenommen: die Serverzeit ersetzt die Uhr des
    // Senders, mit ihr werden Bestätigungen verglichen.
    final sent = event.originServerTs.millisecondsSinceEpoch;
    if (list.rooms[event.roomId]?[event.eventId] == sent) return;
    unawaited(
      track(event.room, event.eventId, event.originServerTs, serverTime: true),
    );
  }

  void _onSync(SyncUpdate update) {
    final current = list;
    if (current.isEmpty) return;
    if (!_synced) {
      _synced = true;
      unawaited(check());
      return;
    }
    final listChanged =
        update.accountData?.any((e) => e.type == deleteOnReadAccountDataType) ??
        false;
    final receiptsChanged =
        update.rooms?.join?.entries.any(
          (room) =>
              current.rooms.containsKey(room.key) &&
              (room.value.ephemeral?.any((e) => e.type == 'm.receipt') ??
                  false),
        ) ??
        false;
    if (listChanged || receiptsChanged) unawaited(check());
  }

  /// Prüft alle offenen Nachrichten und löscht die gelesenen. Läuft immer
  /// nur einmal gleichzeitig; ein Aufruf währenddessen prüft danach erneut.
  Future<void> check() async {
    if (_checking) {
      _checkAgain = true;
      return;
    }
    _checking = true;
    try {
      do {
        _checkAgain = false;
        await _checkOnce();
      } while (_checkAgain);
    } catch (e, s) {
      Logs().w('Nach dem Lesen löschen: Prüfung gescheitert', e, s);
    } finally {
      _checking = false;
    }
  }

  Future<void> _checkOnce() async {
    final me = client.userID;
    if (me == null) return;
    for (final entry in list.rooms.entries) {
      final room = client.getRoomById(RoomId(entry.key));
      if (room == null) continue;
      final pending = entry.value;
      for (final eventId in receiptEventIdsOf(room.receiptState)) {
        if (_eventTs.containsKey(eventId)) continue;
        final known = pending[eventId];
        if (known != null) {
          _eventTs[eventId] = known;
          continue;
        }
        try {
          final event = await room.getEventById(EventId(eventId));
          if (event != null) {
            _eventTs[eventId] = event.originServerTs.millisecondsSinceEpoch;
          }
        } catch (e) {
          Logs().v('Nach dem Lesen löschen: Event $eventId nicht gefunden', e);
        }
      }
      final due = dueDeleteOnReadEvents(
        pending: pending,
        receipts: receiptMarksOf(room.receiptState, (id) => _eventTs[id]),
        ownUserId: me,
        ignoreUser: isBridgeBot,
      );
      for (final eventId in due) {
        await _delete(room, eventId);
      }
    }
  }

  Future<void> _delete(Room room, String eventId) async {
    final retry = _retryAfter[eventId];
    if (retry != null && DateTime.now().isBefore(retry)) return;
    // Ein anderes Gerät kann es inzwischen erledigt haben.
    if (!list.contains(room.id, eventId)) return;
    try {
      final event = await room.getEventById(EventId(eventId));
      if (event != null && !event.redacted) {
        await room.redactEvent(EventId(eventId));
        Logs().i('Nach dem Lesen löschen: $eventId in ${room.id} gelöscht');
      }
    } on MatrixException catch (e) {
      // Der Server lehnt ab (keine Rechte, Event unbekannt …): das wird
      // nichts mehr, also aus der Liste nehmen.
      Logs().w('Nach dem Lesen löschen: $eventId abgelehnt', e);
    } catch (e, s) {
      // Netzfehler: später noch einmal.
      Logs().w('Nach dem Lesen löschen: $eventId nicht gelöscht', e, s);
      _retryAfter[eventId] = DateTime.now().add(const Duration(minutes: 1));
      return;
    }
    _retryAfter.remove(eventId);
    await _update((list) => list.withRemoved(room.id, [eventId]));
  }

  /// Ändert die Liste: sofort lokal, dann in den Account-Daten. Schreiben
  /// läuft nacheinander, jeweils auf dem neuesten Stand.
  Future<void> _update(DeleteOnReadList Function(DeleteOnReadList) change) {
    final write = _writes.then((_) async {
      final before = list;
      final after = change(before);
      if (identical(after, before)) return;
      final content = after.toJson();
      // Gleich lokal übernehmen, damit die nächste Änderung darauf aufbaut;
      // das Sync-Echo bringt denselben Inhalt.
      client.accountData[deleteOnReadAccountDataType] = BasicEvent(
        type: deleteOnReadAccountDataType,
        content: content,
      );
      await client.setAccountData(
        client.userID!,
        deleteOnReadAccountDataType,
        content,
      );
    });
    _writes = write.catchError((Object e, StackTrace s) {
      Logs().w('Nach dem Lesen löschen: Liste nicht gespeichert', e, s);
    });
    return _writes;
  }
}

/// Sendet [text] wie `Room.sendTextEvent` (Markdown, Erwähnungen, Antwort),
/// aber mit der Markierung „Nach dem Lesen löschen“ im Inhalt, und nimmt die
/// Nachricht in die Liste auf. Befehle (`/me` …) werden nicht ausgewertet.
Future<String?> sendDeleteOnReadText(
  Room room,
  String text, {
  Event? inReplyTo,
  String? threadRootEventId,
  String? threadLastEventId,
}) async {
  final content = <String, Object?>{
    'msgtype': MessageTypes.Text,
    'body': text,
    deleteOnReadContentKey: true,
  };
  final mentions = _mentions(room, text, inReplyTo);
  if (mentions != null) content['m.mentions'] = mentions;
  final html = markdown(
    text,
    getEmotePacks: () => room.getImagePacksFlat(ImagePackUsage.emoticon),
    getMention: room.getMention,
    convertLinebreaks: room.client.convertLinebreaksInFormatting,
    enableLatex: room.client.enableLatexMarkdown,
  );
  if (_unescape(html.replaceAll(RegExp(r'<br />\n?'), '\n')) != text) {
    content['format'] = 'org.matrix.custom.html';
    content['formatted_body'] = html;
  }
  final eventId = await room.sendEvent(
    content,
    inReplyTo: inReplyTo,
    threadRootEventId: threadRootEventId == null
        ? null
        : EventId(threadRootEventId),
    threadLastEventId: threadLastEventId == null
        ? null
        : EventId(threadLastEventId),
  );
  if (eventId != null) {
    await DeleteOnReadWatcher.of(
      room.client,
    ).track(room, eventId, DateTime.now());
  }
  return eventId;
}

/// Die Erwähnungen wie in `Room.sendTextEvent`.
Map<String, Object?>? _mentions(Room room, String text, Event? inReplyTo) {
  final potential =
      text
          .split('@')
          .map(
            (part) => part.startsWith('[')
                ? '@${part.split(']').first}]'
                : '@${part.split(RegExp(r'\s+')).first}',
          )
          .toList()
        ..removeAt(0);
  final hasRoomMention = potential.remove('@room');
  final userIds =
      potential
          .map(
            (m) => m.isValidMatrixIdStrict(strictDomainCheck: true)
                ? m
                : room.getMention(m),
          )
          .nonNulls
          .toSet()
          .toList()
        ..remove(room.client.userID);
  if (inReplyTo != null) userIds.add(inReplyTo.senderId);
  if (!hasRoomMention && userIds.isEmpty) return null;
  return {
    if (hasRoomMention) 'room': true,
    if (userIds.isNotEmpty) 'user_ids': userIds,
  };
}

String _unescape(String html) => html
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&amp;', '&');
