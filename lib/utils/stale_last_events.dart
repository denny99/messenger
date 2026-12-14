import 'dart:async';

import 'package:fluffychat/utils/stream_extension.dart';
import 'package:matrix/matrix.dart';

/// Holt Vorschauen nach, die als Platzhalter („Lade … Bitte warten.“)
/// stehen geblieben sind.
///
/// Das SDK setzt den Platzhalter, wenn der Sync für einen Raum nicht alle
/// neuen Nachrichten mitliefert, und lädt die letzte Nachricht dann vom
/// Server. Wird die App vorher beendet (auf dem iPhone ständig), steht der
/// Platzhalter in der Datenbank und wird erst wieder geladen, wenn in dem
/// Raum etwas Neues kommt oder man ihn öffnet. Diese Klasse lädt ihn beim
/// Start und nach jedem Sync selbst nach, höchstens acht Räume auf einmal.
class StaleLastEvents {
  StaleLastEvents._();

  static final _inFlight = <String>{};
  static final _watching = <Client>{};
  static const _maxParallel = 8;

  /// Ob [event] der Platzhalter des SDK ist.
  static bool isPlaceholder(Event? event) =>
      event?.type == EventTypes.refreshingLastEvent;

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
      if (!isPlaceholder(room.lastEvent)) continue;
      if (!_inFlight.add(room.id)) continue;
      unawaited(
        room
            .refreshLastEvent()
            .catchError((Object e) {
              Logs().w('Vorschau von ${room.id} nicht nachgeladen', e);
              return null;
            })
            .whenComplete(() {
              _inFlight.remove(room.id);
              _refresh(client);
            }),
      );
    }
  }
}
