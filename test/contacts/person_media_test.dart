// ignore_for_file: depend_on_referenced_packages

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
      room = Room(id: '!r:x', client: client);
    });

    var n = 0;
    Event event(
      Map<String, Object?> content, {
      String type = EventTypes.Message,
    }) => Event(
      type: type,
      content: content,
      eventId: '\$e${n++}',
      senderId: '@a:x',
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
}
