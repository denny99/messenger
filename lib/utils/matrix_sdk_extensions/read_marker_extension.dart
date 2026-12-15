// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

// Messenger: Port von krille-chan/fluffychat#3764 (Lesebestätigung über
// versteckte Ereignisse wie Reaktionen). Die Auswahl der Ziele steht als reine
// Funktion [readMarkerTargets] daneben, damit sie sich ohne Client testen
// lässt.

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:matrix/matrix.dart';

/// Ein Ereignis für [readMarkerTargets], neueste zuerst: ob es schon beim
/// Server ist, ob der Verlauf es zeigt ([IsStateExtension.isVisibleInGui]) und
/// ob es eine Antwort in einem Thread ist.
typedef ReadMarkerCandidate = ({
  String eventId,
  bool synced,
  bool visible,
  bool inThread,
});

/// Wohin Lesemarke (`m.fully_read`) und Lesebestätigung (`m.read`) gehören.
///
/// Ohne [eventId] wird alles gelesen: die Bestätigung kommt auf das neueste
/// Ereignis (auch eine versteckte Reaktion), die Lesemarke auf die neueste
/// sichtbare Nachricht außerhalb von Threads, denn an ihr steht die Linie
/// „ungelesen“. Mit [eventId] kommt die Lesemarke dorthin und die
/// Bestätigung rückt über direkt folgende versteckte Ereignisse weiter. Der
/// Server zählt verschlüsselte Reaktionen als Mitteilung, weil er nicht sieht,
/// dass es Reaktionen sind; bliebe die Bestätigung auf der letzten sichtbaren
/// Nachricht, bliebe der Raum für immer ungelesen.
///
/// null, wenn es kein Ziel gibt.
({String fullyRead, String receipt})? readMarkerTargets(
  List<ReadMarkerCandidate> events, {
  String? eventId,
}) {
  final synced = events.where((e) => e.synced).toList();
  if (eventId == null) {
    if (synced.isEmpty) return null;
    final latest = synced.first.eventId;
    final visible = synced
        .where((e) => e.visible && !e.inThread)
        .firstOrNull
        ?.eventId;
    return (fullyRead: visible ?? latest, receipt: latest);
  }
  var receipt = eventId;
  final index = synced.indexWhere((e) => e.eventId == eventId);
  for (var i = index - 1; i >= 0; i--) {
    if (synced[i].visible) break;
    receipt = synced[i].eventId;
  }
  return (fullyRead: eventId, receipt: receipt);
}

extension ReadMarkerTimelineExtension on Timeline {
  /// Markiert den Verlauf bis [eventId] als gelesen, ohne [eventId] ganz.
  /// Siehe [readMarkerTargets].
  Future<void> markAsRead({String? eventId}) async {
    final targets = readMarkerTargets([
      for (final e in events)
        (
          eventId: e.eventId,
          synced: e.status.isSynced,
          visible: e.isVisibleInGui,
          inThread: e.relationshipType == RelationshipTypes.thread,
        ),
    ], eventId: eventId);
    if (targets == null) return;
    await room.setReadMarker(
      EventId(targets.fullyRead),
      mRead: targets.receipt,
      public: AppSettings.sendPublicReadReceipts.value,
    );
  }
}

extension MarkAsReadRoomExtension on Room {
  /// Markiert den Raum ohne offenen Verlauf als gelesen (Chatliste,
  /// Mitteilungsaktion). Siehe [ReadMarkerTimelineExtension.markAsRead].
  Future<void> markAsRead({String? eventId}) async {
    final timeline = await getTimeline();
    try {
      await timeline.markAsRead(eventId: eventId);
    } finally {
      timeline.cancelSubscriptions();
    }
    if (markedUnread) await markUnread(false);
  }
}
