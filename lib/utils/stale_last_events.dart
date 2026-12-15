import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:matrix/matrix.dart';

/// Repariert Vorschauen in der Chatliste, nach denen falsch sortiert würde.
///
/// - Platzhalter („Lade … Bitte warten.“): Das SDK setzt ihn, wenn der Sync
///   für einen Raum nicht alle neuen Nachrichten mitliefert, und lädt die
///   letzte Nachricht dann vom Server. Wird die App vorher beendet (auf dem
///   iPhone ständig), steht der Platzhalter in der Datenbank und wird erst
///   wieder geladen, wenn in dem Raum etwas Neues kommt oder man ihn öffnet.
/// - Bearbeitungen: Das SDK nimmt auch eine Bearbeitung als letzte Nachricht
///   und sortiert nach ihrem Zeitpunkt. Bridges bearbeiten alte Nachrichten
///   nachträglich (WhatsApp lädt Medien aus dem Verlauf nach), der Chat stünde
///   dann mit der Zeit des Abgleichs oben. Vorschau wird die neueste Nachricht,
///   die keine Bearbeitung ist; ist das die bearbeitete, mit deren neuem Inhalt.
///
/// Läuft beim Start und nach jedem Sync, höchstens acht Räume auf einmal.
class StaleLastEvents {
  StaleLastEvents._();

  static final _inFlight = <String>{};
  static final _watching = <Client>{};
  static const _maxParallel = 8;

  /// Bearbeitungen, die in diesem Lauf schon versucht wurden (auch erfolglos),
  /// damit ein Fehler keine Schleife auslöst.
  static final _triedEdits = <String>{};

  /// Steht in `unsigned` einer Bearbeitung, die schon die Zeit der
  /// bearbeiteten Nachricht trägt; überlebt das Speichern in der Datenbank.
  static const _retimedKey = 'com.deltastone.retimed';

  /// Wie viele Nachrichten vor einer Bearbeitung nach der neuesten echten
  /// Nachricht gesucht wird.
  static const _searchLimit = 20;

  /// Ob [event] der Platzhalter des SDK ist.
  static bool isPlaceholder(Event? event) =>
      event?.type == EventTypes.refreshingLastEvent;

  static bool _isEdit(Map<String, Object?> content) =>
      content.tryGetMap<String, Object?>('m.relates_to')?['rel_type'] ==
      RelationshipTypes.edit;

  static bool _needsRetime(Event? event) =>
      event != null &&
      _isEdit(event.content) &&
      event.unsigned?[_retimedKey] != true &&
      !_triedEdits.contains(event.eventId);

  static void watch(Client client) {
    _refresh(client);
    if (!_watching.add(client)) return;
    client.onSync.stream
        .rateLimit(const Duration(seconds: 5))
        .listen((_) => _refresh(client));
  }

  static void _refresh(Client client) {
    for (final room in client.rooms) {
      if (_inFlight.length >= _maxParallel) return;
      if (room.membership != Membership.join) continue;
      final lastEvent = room.lastEvent;
      final Future<void> Function() repair;
      if (isPlaceholder(lastEvent)) {
        repair = room.refreshLastEvent;
      } else if (_needsRetime(lastEvent)) {
        repair = () => _replaceEdit(room, lastEvent!);
      } else {
        continue;
      }
      if (!_inFlight.add(room.id)) continue;
      unawaited(
        repair()
            .catchError((Object e) {
              Logs().w('Vorschau von ${room.id} nicht repariert', e);
            })
            .whenComplete(() {
              _inFlight.remove(room.id);
              _refresh(client);
            }),
      );
    }
  }

  static Future<void> _replaceEdit(Room room, Event edit) async {
    _triedEdits.add(edit.eventId);
    final client = room.client;
    final filter = StateFilter(types: client.roomPreviewLastEvents.toList());
    final response = await client.getRoomEvents(
      room.id,
      Direction.b,
      limit: _searchLimit,
      filter: jsonEncode(filter.toJson()),
    );
    final newest = response.chunk.firstWhereOrNull((e) => !_isEdit(e.content));
    if (newest == null ||
        !newest.originServerTs.isBefore(edit.originServerTs) ||
        room.lastEvent?.eventId != edit.eventId) {
      return;
    }

    if (newest.eventId == edit.relationshipEventId) {
      room.lastEvent = Event.fromJson({
        ...edit.toJson(),
        'origin_server_ts': newest.originServerTs.millisecondsSinceEpoch,
        'unsigned': {...?edit.unsigned, _retimedKey: true},
      }, room);
    } else {
      final event = Event.fromMatrixEvent(
        newest,
        room,
        status: EventStatus.synced,
      );
      room.lastEvent =
          await client.encryption?.decryptRoomEvent(event) ?? event;
    }

    // Wie Room.refreshLastEvent: ein leerer Sync speichert die Vorschau und
    // sortiert die Chatliste neu.
    await client.database.transaction(
      () => client.handleSync(
        SyncUpdate(
          nextBatch: '',
          rooms: RoomsUpdate(
            join: {
              room.id: JoinedRoomUpdate(
                timeline: TimelineUpdate(limited: false),
              ),
            },
          ),
        ),
      ),
    );
    // Lädt das SDK die Bearbeitung später erneut, wird sie wieder ersetzt.
    _triedEdits.remove(edit.eventId);
  }
}
