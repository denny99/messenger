// ignore_for_file: depend_on_referenced_packages

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/person_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

typedef _Item = ({String id, int ts});

void main() {
  group('sharedMediaKind', () {
    late Room room;
    setUpAll(() async {
      // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
      final client = Client(
        'person_media_test',
        database: await MatrixSdkDatabase.init(
          'person_media_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
      room = Room(id: RoomId('!r:x'), client: client);
    });

    var n = 0;
    Event event(
      Map<String, Object?> content, {
      String type = EventTypes.Message,
    }) => Event(
      type: type,
      content: content,
      eventId: EventId('\$e${n++}'),
      senderId: UserId('@a:x'),
      originServerTs: DateTime(2026),
      room: room,
    );

    test('Bilder, Videos, Audio und Dateien mit Anhang', () {
      expect(
        sharedMediaKind(event({'msgtype': 'm.image', 'url': 'mxc://x/1'})),
        SharedMediaKind.image,
      );
      expect(
        sharedMediaKind(
          event({
            'msgtype': 'm.video',
            'file': {'url': 'mxc://x/2'},
          }),
        ),
        SharedMediaKind.video,
      );
      expect(
        sharedMediaKind(
          event({
            'msgtype': 'm.audio',
            'url': 'mxc://x/3',
            'org.matrix.msc3245.voice': {},
          }),
        ),
        SharedMediaKind.audio,
      );
      expect(
        sharedMediaKind(
          event({
            'msgtype': 'm.file',
            'body': 'Rechnung.pdf',
            'url': 'mxc://x/4',
          }),
        ),
        SharedMediaKind.file,
      );
    });

    test('Text, Sticker, ohne Anhang, Bearbeitung und Mail-HTML nicht', () {
      expect(sharedMediaKind(event({'msgtype': 'm.text', 'body': 'x'})), null);
      expect(
        sharedMediaKind(
          event({'body': 'x', 'url': 'mxc://x/5'}, type: EventTypes.Sticker),
        ),
        null,
      );
      expect(sharedMediaKind(event({'msgtype': 'm.image', 'body': 'x'})), null);
      expect(
        sharedMediaKind(
          event({
            'msgtype': 'm.image',
            'url': 'mxc://x/6',
            'm.relates_to': {'rel_type': 'm.replace', 'event_id': r'$alt'},
          }),
        ),
        null,
      );
      expect(
        sharedMediaKind(
          event({
            'msgtype': 'm.file',
            'body': 'original-email.html.gz',
            'url': 'mxc://x/7',
          }),
        ),
        null,
      );
    });
  });

  group('MediaMerger', () {
    /// Quellen als Seiten, neueste zuerst; jede Seite deckt bis zu ihrem
    /// ältesten Eintrag ab.
    MediaMerger<_Item> merger(
      Map<String, List<List<_Item>>> pages, {
      List<String>? calls,
      int maxFetches = 8,
    }) => MediaMerger<_Item>(
      sources: pages.keys.toList(),
      timeOf: (i) => DateTime.fromMillisecondsSinceEpoch(i.ts),
      idOf: (i) => i.id,
      maxFetchesPerLoad: maxFetches,
      fetch: (source, batch) async {
        calls?.add('$source:${batch ?? 0}');
        final index = batch == null ? 0 : int.parse(batch);
        final list = pages[source]!;
        final page = list[index];
        final last = index == list.length - 1;
        return (
          items: page,
          nextBatch: last ? null : '${index + 1}',
          until: page.isEmpty
              ? null
              : DateTime.fromMillisecondsSinceEpoch(page.last.ts),
        );
      },
    );

    test('führt Quellen zusammen, neueste zuerst, ohne Doppelte', () async {
      final m = merger({
        'whatsapp': [
          [(id: 'w1', ts: 900), (id: 'w2', ts: 500)],
          [(id: 'w3', ts: 300), (id: 'w2', ts: 500)],
        ],
        'mail': [
          [(id: 'm1', ts: 800), (id: 'm2', ts: 100)],
        ],
      });
      await m.loadMore(count: 100);
      expect(m.endReached, isTrue);
      expect(m.ready.map((i) => i.id), ['w1', 'm1', 'w2', 'w3', 'm2']);
    });

    test('hält Funde zurück, bis keine Quelle Neueres liefern kann', () async {
      final calls = <String>[];
      final m = merger({
        // WhatsApp reicht mit der ersten Seite nur bis 700 zurück.
        'whatsapp': [
          [(id: 'w1', ts: 900), (id: 'w2', ts: 700)],
          [(id: 'w3', ts: 650), (id: 'w4', ts: 50)],
        ],
        // Mail liefert gleich alles bis 100.
        'mail': [
          [(id: 'm1', ts: 800), (id: 'm2', ts: 600), (id: 'm3', ts: 100)],
          [],
        ],
      }, calls: calls);
      await m.loadMore(count: 2);
      // m2 (600) darf noch nicht vor w3 (650) erscheinen: nur bis 700 fertig.
      expect(m.ready.map((i) => i.id), ['w1', 'm1']);
      expect(m.searchedUntil, DateTime.fromMillisecondsSinceEpoch(700));
      expect(calls, ['whatsapp:0', 'mail:0']);

      await m.loadMore(count: 2);
      // Nachgeladen wird die Quelle, die am wenigsten weit zurückreicht.
      expect(calls.last, 'whatsapp:1');
      expect(m.ready.map((i) => i.id), ['w1', 'm1', 'w2', 'w3', 'm2']);
      expect(m.endReached, isFalse);
    });

    test('Filter zählt nur passende Funde', () async {
      final m = merger({
        'a': [
          [(id: 'bild1', ts: 900), (id: 'datei1', ts: 800)],
          [(id: 'datei2', ts: 700)],
          [(id: 'bild2', ts: 600)],
        ],
      });
      final added = await m.loadMore(
        count: 2,
        where: (i) => i.id.startsWith('bild'),
      );
      expect(added, 2);
      expect(m.endReached, isTrue);
    });

    test('ohne Fortschritt endet eine Quelle statt endlos zu laden', () async {
      final calls = <String>[];
      final m = MediaMerger<_Item>(
        sources: ['leer'],
        timeOf: (i) => DateTime.fromMillisecondsSinceEpoch(i.ts),
        idOf: (i) => i.id,
        fetch: (source, batch) async {
          calls.add(batch ?? '-');
          return (items: <_Item>[], nextBatch: 'immer', until: null);
        },
      );
      await m.loadMore(count: 10);
      expect(m.endReached, isTrue);
      expect(calls.length, lessThanOrEqualTo(4));
    });

    test('höchstens maxFetchesPerLoad Seiten je Aufruf', () async {
      final calls = <String>[];
      final m = merger(
        {
          'lang': [
            for (var p = 0; p < 20; p++) [(id: 't$p', ts: 10000 - p)],
          ],
        },
        calls: calls,
        maxFetches: 3,
      );
      await m.loadMore(count: 100);
      expect(calls.length, 3);
      expect(m.endReached, isFalse);
    });

    test('nach dispose wird nichts mehr geladen', () async {
      final calls = <String>[];
      final m = merger({
        'a': [
          [(id: 'a1', ts: 9)],
          [(id: 'a2', ts: 8)],
        ],
      }, calls: calls);
      m.dispose();
      expect(await m.loadMore(), 0);
      expect(calls, isEmpty);
    });

    test('eine fehlerhafte Quelle hält die anderen nicht auf', () async {
      final m = MediaMerger<_Item>(
        sources: ['kaputt', 'gut'],
        timeOf: (i) => DateTime.fromMillisecondsSinceEpoch(i.ts),
        idOf: (i) => i.id,
        fetch: (source, batch) async {
          if (source == 'kaputt') throw Exception('weg');
          return (
            items: [(id: 'g1', ts: 5)],
            nextBatch: null,
            until: DateTime.fromMillisecondsSinceEpoch(5),
          );
        },
      );
      await m.loadMore();
      expect(m.ready.map((i) => i.id), ['g1']);
      expect(m.endReached, isTrue);
    });
  });

  group('MediaGallery', () {
    late Room roomA, roomB;
    setUpAll(() async {
      final client = Client(
        'media_gallery_test',
        database: await MatrixSdkDatabase.init(
          'media_gallery_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
      roomA = Room(id: RoomId('!a:x'), client: client);
      roomB = Room(id: RoomId('!b:x'), client: client);
    });

    /// Ein Fund: [kind] image/video/file, [ts] Zeit, Raum A oder B.
    SharedMedia media(
      String id,
      int ts, {
      String kind = 'image',
      bool a = true,
    }) {
      final msgtype = switch (kind) {
        'video' => MessageTypes.Video,
        'file' => MessageTypes.File,
        _ => MessageTypes.Image,
      };
      final event = Event(
        type: EventTypes.Message,
        content: {'msgtype': msgtype, 'body': id, 'url': 'mxc://x/$id'},
        eventId: EventId('\$$id'),
        senderId: UserId('@a:x'),
        originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
        room: a ? roomA : roomB,
      );
      return SharedMedia(event, sharedMediaKind(event)!, ChatNetwork.matrix);
    }

    /// Zwei Räume als Quellen, je Seite eine Liste, neueste zuerst; dazu
    /// die Sammlung wie im Raster ([MediaMerger.ready], nur Visuelles).
    ({MediaMerger<SharedMedia> merger, MediaGallery gallery}) setup(
      Map<String, List<List<SharedMedia>>> pages, {
      bool videos = true,
      List<String>? calls,
    }) {
      final merger = MediaMerger<SharedMedia>(
        sources: pages.keys.toList(),
        timeOf: (m) => m.time,
        idOf: (m) => m.event.eventId,
        maxFetchesPerLoad: 1,
        fetch: (source, batch) async {
          calls?.add('$source:${batch ?? 0}');
          final index = batch == null ? 0 : int.parse(batch);
          final list = pages[source]!;
          final page = list[index];
          return (
            items: page,
            nextBatch: index == list.length - 1 ? null : '${index + 1}',
            // Knapp hinter dem ältesten Fund: die Seite ist ganz fertig.
            until: page.isEmpty
                ? null
                : page.last.time.subtract(const Duration(milliseconds: 1)),
          );
        },
      );
      final gallery = MediaGallery(
        visuals: () => [
          for (final m in merger.ready)
            if (m.kind.isVisual) m,
        ],
        loadMore: () =>
            merger.loadMore(count: 2, where: (m) => m.kind.isVisual),
        endReached: () => merger.endReached,
        videos: videos,
      );
      return (merger: merger, gallery: gallery);
    }

    List<String> ids(List<Event> events) => [
      for (final e in events) e.eventId.substring(1),
    ];

    test('Reihenfolge des Rasters über alle Räume, ohne Dateien', () async {
      final s = setup({
        'A': [
          [media('a1', 90), media('a2', 50, kind: 'file'), media('a3', 30)],
        ],
        'B': [
          [media('b1', 70, kind: 'video', a: false), media('b2', 40, a: false)],
        ],
      });
      await s.merger.loadMore();
      expect(ids(s.gallery.events), ['a1', 'b1', 'b2', 'a3']);
      // Ohne Videoplayer keine Videos.
      final noVideo = MediaGallery(
        visuals: () => [
          for (final m in s.merger.ready)
            if (m.kind.isVisual) m,
        ],
        loadMore: () async => 0,
        endReached: () => true,
        videos: false,
      );
      expect(ids(noVideo.events), ['a1', 'b2', 'a3']);
    });

    test('lädt nahe am Ende nach, hängt hinten an', () async {
      final s = setup({
        'A': [
          [media('a1', 100), media('a2', 90), media('a3', 80)],
          [media('a4', 40), media('a5', 30)],
        ],
        'B': [
          [media('b1', 95, a: false), media('b2', 85, a: false)],
          [media('b3', 35, a: false)],
        ],
      });
      await s.merger.loadMore();
      final first = s.gallery.events;
      // a3 wartet, bis B so weit zurück gelesen ist.
      expect(ids(first), ['a1', 'b1', 'a2', 'b2']);
      // Weit vom Ende: nichts tun.
      expect(s.gallery.shouldLoadMore(0, 10), isFalse);
      expect(await s.gallery.maybeLoadMore(0, 10), isNull);
      // Innerhalb von preloadDistance: nachladen.
      final index = first.length - 1 - MediaGallery.preloadDistance;
      expect(s.gallery.shouldLoadMore(index, first.length), isTrue);
      final more = await s.gallery.maybeLoadMore(index, first.length);
      expect(more, isNotNull);
      // Was schon da war, bleibt vorn in derselben Reihenfolge.
      expect(ids(more!).take(first.length), ids(first));
      expect(more.length, greaterThan(first.length));
      // Bis zum Ende: alles da, dann kein Nachladen mehr.
      var list = more;
      while (!s.merger.endReached) {
        list = await s.gallery.more();
      }
      expect(ids(list), ['a1', 'b1', 'a2', 'b2', 'a3', 'a4', 'b3', 'a5']);
      expect(s.gallery.shouldLoadMore(list.length - 1, list.length), isFalse);
    });

    test('findet ein Lauf nichts Zeigbares, sucht er weiter', () async {
      final calls = <String>[];
      final s = setup(
        {
          'A': [
            [media('a1', 100)],
            [media('v1', 80, kind: 'video'), media('v2', 70, kind: 'video')],
            [media('a2', 60)],
          ],
        },
        videos: false,
        calls: calls,
      );
      await s.merger.loadMore(count: 1, where: (m) => m.kind.isVisual);
      expect(ids(s.gallery.events), ['a1']);
      final more = await s.gallery.maybeLoadMore(0, 1);
      // Die Videos zählen nicht; es wird weitergesucht bis a2.
      expect(ids(more!), ['a1', 'a2']);
      expect(calls, ['A:0', 'A:1', 'A:2']);
    });

    test('ohne Fund erst wieder am letzten Eintrag', () async {
      var loads = 0;
      final gallery = MediaGallery(
        visuals: () => [media('x1', 100), media('x2', 90), media('x3', 80)],
        loadMore: () async {
          loads++;
          return 0;
        },
        endReached: () => false,
        videos: true,
      );
      expect(await gallery.maybeLoadMore(1, 3), isNotNull);
      expect(loads, 1);
      // Nichts gefunden: vorletzter Eintrag lädt nicht mehr von selbst …
      expect(gallery.shouldLoadMore(1, 3), isFalse);
      // … der letzte schon.
      expect(gallery.shouldLoadMore(2, 3), isTrue);
    });
  });
}
