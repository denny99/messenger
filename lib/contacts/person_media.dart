import 'dart:async';

import 'package:fluffychat/person_chat/deleted_chats.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

import 'contact_index.dart';

/// Medien und Dateien einer Person aus allen ihren Chats, über alle Netze.
///
/// Jeder Raum wird mit [Room.searchEvents] rückwärts durchsucht (erst die
/// lokale Datenbank, dann seitenweise `/messages` vom Server, entschlüsselt
/// im SDK). Ein Synapse-Filter `contains_url: true` hilft hier nicht: die
/// Bridge-Räume sind verschlüsselt, der Server sieht nur `m.room.encrypted`
/// ohne `url`. Deshalb wird lokal gefiltert ([isSharedMedia]).
///
/// Die Räume werden zeitlich zusammengeführt ([MediaMerger]): ein Fund gilt
/// erst als fertig, wenn kein Raum mehr etwas Neueres liefern kann. So bleibt
/// die Reihenfolge „neueste zuerst“ stabil, auch wenn ein Raum weiter
/// zurückreicht als ein anderer.

/// Art eines geteilten Inhalts: Fotos und Videos kommen ins Raster, alles
/// andere in die Dateiliste.
enum SharedMediaKind { image, video, audio, file }

extension SharedMediaKindX on SharedMediaKind {
  bool get isVisual =>
      this == SharedMediaKind.image || this == SharedMediaKind.video;
}

/// Die HTML-Fassung einer Mail, die die Mail-Bridge als Datei mitschickt;
/// das ist die Mail selbst, kein Anhang.
const _emailBodyFileNames = {'original-email.html', 'original-email.html.gz'};

/// Art des geteilten Inhalts in [event], oder null, wenn [event] keiner ist:
/// nur echte Nachrichten mit Anhang, keine Sticker, keine gelöschten, keine
/// Bearbeitungen, nicht die HTML-Fassung einer Mail.
SharedMediaKind? sharedMediaKind(Event event) {
  if (event.type != EventTypes.Message) return null;
  if (event.redacted) return null;
  if (event.relationshipType == RelationshipTypes.edit) return null;
  if (!event.hasAttachment) return null;
  switch (event.messageType) {
    case MessageTypes.Image:
      return SharedMediaKind.image;
    case MessageTypes.Video:
      return SharedMediaKind.video;
    case MessageTypes.Audio:
      return SharedMediaKind.audio;
    case MessageTypes.File:
      final name = (event.content.tryGet<String>('filename') ?? event.body)
          .trim()
          .toLowerCase();
      if (_emailBodyFileNames.contains(name)) return null;
      return SharedMediaKind.file;
    default:
      return null;
  }
}

bool isSharedMedia(Event event) => sharedMediaKind(event) != null;

/// Eine Seite aus einer Quelle: die Funde, das Token für die nächste Seite
/// (null: Anfang des Verlaufs erreicht) und wie weit zurück durchsucht wurde.
typedef MediaPage<T> = ({List<T> items, String? nextBatch, DateTime? until});

typedef MediaPageFetcher<T> =
    Future<MediaPage<T>> Function(String source, String? nextBatch);

class _SourceState<T> {
  final String id;
  bool started = false;
  bool ended = false;
  String? nextBatch;

  /// Bis hierhin (einschließlich) ist alles Neuere geliefert.
  DateTime? until;
  int emptyPages = 0;

  _SourceState(this.id);
}

/// Führt mehrere rückwärts gelesene Quellen zu einer Liste „neueste zuerst“
/// zusammen. Ohne Flutter und ohne Matrix testbar.
class MediaMerger<T> {
  final List<String> sources;
  final MediaPageFetcher<T> fetch;
  final DateTime Function(T) timeOf;
  final String Function(T) idOf;

  /// Höchstens so viele Seiten je [loadMore], damit ein Verlauf ohne Medien
  /// nicht in einem Rutsch ganz durchsucht wird.
  final int maxFetchesPerLoad;

  /// Nach so vielen Seiten ohne Fortschritt gilt eine Quelle als zu Ende.
  static const _maxEmptyPages = 3;

  final Map<String, _SourceState<T>> _state;
  final List<T> _buffer = [];
  final Set<String> _seen = {};
  Future<void>? _running;
  bool _disposed = false;

  MediaMerger({
    required this.sources,
    required this.fetch,
    required this.timeOf,
    required this.idOf,
    this.maxFetchesPerLoad = 8,
  }) : _state = {for (final s in sources) s: _SourceState<T>(s)};

  /// Ob alle Quellen bis zum Anfang gelesen sind.
  bool get endReached => _state.values.every((s) => s.ended);

  bool get isLoading => _running != null;

  /// Bis wohin alle Quellen durchsucht sind; null, solange eine Quelle noch
  /// gar nicht gelesen wurde oder wenn alles gelesen ist.
  DateTime? get searchedUntil {
    if (endReached) return null;
    DateTime? frontier;
    for (final s in _state.values) {
      if (s.ended) continue;
      final until = s.until;
      if (until == null) return null;
      if (frontier == null || until.isAfter(frontier)) frontier = until;
    }
    return frontier;
  }

  /// Die fertigen Funde, neueste zuerst: alles, was neuer ist als die Stelle,
  /// bis zu der jede noch offene Quelle gelesen ist.
  List<T> get ready {
    final all = endReached;
    final frontier = searchedUntil;
    if (!all && frontier == null) return [];
    final list = [
      for (final item in _buffer)
        if (all || timeOf(item).isAfter(frontier!)) item,
    ];
    list.sort((a, b) => timeOf(b).compareTo(timeOf(a)));
    return list;
  }

  /// Lädt, bis [count] weitere fertige Funde (die [where] erfüllen) da sind,
  /// alle Quellen zu Ende sind oder [maxFetchesPerLoad] Seiten gelesen
  /// wurden. Gibt zurück, wie viele neue fertige Funde es gab. Gleichzeitige
  /// Aufrufe warten auf denselben Lauf.
  Future<int> loadMore({int count = 30, bool Function(T)? where}) async {
    bool matches(T item) => where == null || where(item);
    final before = ready.where(matches).length;
    while (_running != null) {
      await _running;
    }
    if (_disposed) return 0;
    final run = _load(before + count, matches);
    _running = run;
    try {
      await run;
    } finally {
      _running = null;
    }
    return ready.where(matches).length - before;
  }

  Future<void> _load(int target, bool Function(T) matches) async {
    var fetches = 0;
    // Erste Runde: jede Quelle einmal, gleichzeitig.
    final fresh = _state.values.where((s) => !s.started).toList();
    if (fresh.isNotEmpty) {
      await Future.wait(fresh.map(_fetchPage));
      fetches++;
    }
    while (!_disposed &&
        !endReached &&
        fetches < maxFetchesPerLoad &&
        ready.where(matches).length < target) {
      // Die Quelle, die am wenigsten weit zurück gelesen ist, hält die
      // fertigen Funde auf: sie als nächste lesen.
      _SourceState<T>? next;
      for (final s in _state.values) {
        if (s.ended) continue;
        if (next == null || s.until!.isAfter(next.until!)) next = s;
      }
      if (next == null) break;
      await _fetchPage(next);
      fetches++;
    }
  }

  Future<void> _fetchPage(_SourceState<T> s) async {
    s.started = true;
    final previousBatch = s.nextBatch;
    final previousUntil = s.until;
    MediaPage<T> page;
    try {
      page = await fetch(s.id, s.nextBatch);
    } catch (e, st) {
      Logs().w('Medien: Seite aus ${s.id} nicht geladen', e, st);
      s.ended = true;
      return;
    }
    if (_disposed) return;
    for (final item in page.items) {
      if (_seen.add(idOf(item))) {
        _buffer.add(item);
      }
    }
    final until = page.until;
    if (until != null && (s.until == null || until.isBefore(s.until!))) {
      s.until = until;
    }
    // Ohne Zeitangabe: der älteste Fund, sonst „jetzt“, damit die Quelle
    // die anderen nicht für immer aufhält.
    s.until ??= page.items.isEmpty
        ? DateTime.now()
        : page.items.map(timeOf).reduce((a, b) => a.isBefore(b) ? a : b);
    s.nextBatch = page.nextBatch;
    if (page.nextBatch == null ||
        (previousBatch != null && page.nextBatch == previousBatch)) {
      s.ended = true;
      return;
    }
    final progressed =
        page.items.isNotEmpty ||
        previousUntil == null ||
        s.until!.isBefore(previousUntil);
    s.emptyPages = progressed ? 0 : s.emptyPages + 1;
    if (s.emptyPages >= _maxEmptyPages) s.ended = true;
  }

  /// Bricht ab: laufende Seiten werden verworfen, nichts wird mehr geladen.
  void dispose() => _disposed = true;
}

/// Ein geteilter Inhalt mit seinem Netz.
class SharedMedia {
  final Event event;
  final SharedMediaKind kind;
  final ChatNetwork network;

  const SharedMedia(this.event, this.kind, this.network);

  DateTime get time => event.originServerTs;
}

/// Lädt die Medien und Dateien aus den Chats einer Person und meldet
/// Änderungen (für die Ansicht).
class PersonMediaLoader extends ChangeNotifier {
  final Map<String, ContactChat> _chats;
  late final MediaMerger<SharedMedia> _merger;

  /// Ereignisse je Server-Seite; auch die Größe der Datenbank-Stücke.
  static const pageSize = 250;

  PersonMediaLoader(List<ContactChat> chats)
    : _chats = {for (final c in chats) c.room.id: c} {
    _merger = MediaMerger<SharedMedia>(
      sources: _chats.keys.toList(),
      fetch: _fetch,
      timeOf: (m) => m.time,
      idOf: (m) => m.event.eventId,
    );
  }

  /// Die Räume, aus denen geladen wird; zum Vergleich, ob neu zu laden ist.
  Set<String> get roomIds => _chats.keys.toSet();

  List<SharedMedia> get items => _merger.ready;
  List<SharedMedia> get visuals => [
    for (final m in items)
      if (m.kind.isVisual) m,
  ];
  List<SharedMedia> get files => [
    for (final m in items)
      if (!m.kind.isVisual) m,
  ];

  bool get endReached => _merger.endReached;
  bool get isLoading => _merger.isLoading;
  DateTime? get searchedUntil => _merger.searchedUntil;

  Future<MediaPage<SharedMedia>> _fetch(String roomId, String? batch) async {
    final chat = _chats[roomId]!;
    final result = await chat.room.searchEvents(
      searchFunc: isSharedMedia,
      nextBatch: batch,
      limit: pageSize,
    );
    // Messenger (Chat löschen): Medien von vor dem Löschen bleiben weg, und
    // die Suche hört dort auf.
    final clearedAt = chatClearedAt(chat.room);
    return (
      items: [
        for (final event in result.events)
          if (!isClearedEvent(event, clearedAt))
            if (sharedMediaKind(event) case final kind?)
              SharedMedia(event, kind, chat.network),
      ],
      nextBatch: reachedClear(result.searchedUntil, clearedAt)
          ? null
          : result.nextBatch,
      until: result.searchedUntil,
    );
  }

  /// Lädt [count] weitere Funde, nur Fotos/Videos ([visual] true), nur
  /// Dateien ([visual] false) oder alles. Gibt zurück, wie viele dazukamen.
  Future<int> loadMore({int count = 30, bool? visual}) async {
    // Eine noch offene Vollansicht kann nach einem Neustart den alten Lader
    // fragen.
    if (_disposed) return 0;
    final future = _merger.loadMore(
      count: count,
      where: visual == null ? null : (m) => m.kind.isVisual == visual,
    );
    notifyListeners();
    final added = await future;
    if (!_disposed) notifyListeners();
    return added;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _merger.dispose();
    super.dispose();
  }
}

/// Reihenfolge und Nachladen der Vollansicht über die ganze Sammlung einer
/// Person: dieselbe Reihenfolge wie das Raster (neueste zuerst, über alle
/// Räume), nur was die Vollansicht zeigen kann (Fotos, Videos nur mit
/// Player). Kommt die Ansicht ans Ende, lädt sie über denselben Lader nach.
class MediaGallery {
  final List<SharedMedia> Function() _visuals;
  final Future<int> Function() _loadMore;
  final bool Function() _endReached;

  /// Ob Videos mit in die Ansicht kommen (nur wo es einen Player gibt).
  final bool videos;

  /// So viele Seiten vor dem Ende wird nachgeladen.
  static const preloadDistance = 3;

  /// Höchstens so viele Läufe je [more], wenn ein Lauf nur Unzeigbares
  /// findet (z. B. Videos ohne Player).
  static const _maxRuns = 3;

  bool _loading = false;

  /// Ob der letzte Lauf etwas Zeigbares gefunden hat. Ohne Fund wird erst
  /// wieder gesucht, wenn die Ansicht ganz am Ende steht (schont lange
  /// Verläufe ohne Medien beim Hin- und Herwischen).
  bool _lastFound = true;

  MediaGallery({
    required List<SharedMedia> Function() visuals,
    required Future<int> Function() loadMore,
    required bool Function() endReached,
    required this.videos,
  }) : _visuals = visuals,
       _loadMore = loadMore,
       _endReached = endReached;

  MediaGallery.ofLoader(PersonMediaLoader loader, {required bool videos})
    : this(
        visuals: () => loader.visuals,
        loadMore: () => loader.loadMore(visual: true),
        endReached: () => loader.endReached,
        videos: videos,
      );

  bool _shows(SharedMedia m) =>
      m.kind == SharedMediaKind.image ||
      (videos && m.kind == SharedMediaKind.video);

  /// Was die Ansicht zeigt, in der Reihenfolge des Rasters.
  List<Event> get events => [
    for (final m in _visuals())
      if (_shows(m)) m.event,
  ];

  bool get isLoading => _loading;

  /// Ob an Stelle [index] einer Liste mit [length] Einträgen nachzuladen ist.
  bool shouldLoadMore(int index, int length) {
    if (_loading || _endReached()) return false;
    if (index < length - 1 - preloadDistance) return false;
    return _lastFound || index >= length - 1;
  }

  /// Lädt nach, wenn [shouldLoadMore]; gibt dann die neue Liste zurück,
  /// sonst null.
  Future<List<Event>?> maybeLoadMore(int index, int length) async {
    if (!shouldLoadMore(index, length)) return null;
    return more();
  }

  /// Lädt weiter, bis neue zeigbare Funde da sind, nichts mehr kommt oder
  /// alles durchsucht ist, und gibt die neue Liste zurück.
  Future<List<Event>> more() async {
    _loading = true;
    try {
      final before = events.length;
      for (var run = 0; run < _maxRuns && !_endReached(); run++) {
        final added = await _loadMore();
        if (events.length > before || added == 0) break;
      }
      final list = events;
      _lastFound = list.length > before;
      return list;
    } finally {
      _loading = false;
    }
  }
}
