// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:convert';

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/app_icon_menu.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _claudeJson =
    '{"id": "claude", "display_name": "Claude", "avatar": "wave.webp", '
    '"attribution": null, "license": "Test", "stickers": ['
    '{"key": "wave", "body": "Claude winkt", "file": "wave.webp"}, '
    '{"key": "heart", "body": "Herz", "file": "heart.webp"}]}';

const _notoJson =
    '{"id": "noto", "display_name": "Noto Animated Emoji", '
    '"avatar": "smile.webp", "attribution": "Google", '
    '"license": "CC BY 4.0", "stickers": ['
    '{"key": "smile", "body": "Lächeln", "file": "smile.webp"}]}';

LoadedStickerPack _pack(String json, Map<String, int> sizes) =>
    LoadedStickerPack(BundledStickerPack.parse(json), json, {
      for (final e in sizes.entries) e.key: Uint8List(e.value),
    });

/// Attrappe des Kontos: zählt Uploads, State-Events und Raum-Anlagen.
class _FakeBackend implements StickerPackBackend {
  final data = <String, Map<String, Object?>>{};
  final joined = <String>{};
  final uploads = <String>[];
  final states = <String, Map<String, Object?>>{};
  var roomsCreated = 0;
  var accountDataWrites = 0;
  String? failUploadOf;

  @override
  Map<String, Object?>? accountData(String type) => data[type];

  @override
  Future<void> setAccountData(String type, Map<String, Object?> content) async {
    accountDataWrites++;
    // Wie über den Server: JSON hin und zurück.
    data[type] = jsonDecode(jsonEncode(content)) as Map<String, Object?>;
  }

  @override
  bool hasJoinedRoom(String roomId) => joined.contains(roomId);

  @override
  Future<String> createStickerRoom() async {
    final id = '!sticker${++roomsCreated}:x';
    joined.add(id);
    return id;
  }

  @override
  Future<Uri> upload(Uint8List bytes, String filename) async {
    if (filename == failUploadOf) throw Exception('Upload kaputt');
    uploads.add(filename);
    return Uri.parse('mxc://x/${uploads.length}-$filename');
  }

  @override
  Future<void> setRoomState(
    String roomId,
    String type,
    String stateKey,
    Map<String, Object?> content,
  ) async {
    states['$roomId|$type|$stateKey'] = content;
  }

  void resetCounters() {
    uploads.clear();
    states.clear();
    roomsCreated = 0;
    accountDataWrites = 0;
  }
}

/// Bundle mit einem AssetManifest aus [files].
class _FakeBundle extends CachingAssetBundle {
  final Map<String, Uint8List> files;
  _FakeBundle(this.files);

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final k in files.keys)
          k: [
            {'asset': k},
          ],
      })!;
    }
    final bytes = files[key];
    if (bytes == null) throw Exception('fehlt: $key');
    return ByteData.sublistView(bytes);
  }
}

void main() {
  group('pack.json und Hash', () {
    test('liest die Felder', () {
      final pack = BundledStickerPack.parse(_claudeJson);
      expect(pack.id, 'claude');
      expect(pack.displayName, 'Claude');
      expect(pack.attribution, isNull);
      expect(pack.license, 'Test');
      expect(pack.stickers.map((s) => s.key), ['wave', 'heart']);
      expect(pack.stickers.first.body, 'Claude winkt');
      // Paketbild ist schon ein Sticker: jede Datei einmal.
      expect(pack.files, ['wave.webp', 'heart.webp']);
    });

    test('Hash hängt an pack.json, Dateinamen und Größen', () {
      final a = stickerPackHash(_claudeJson, {
        'wave.webp': 10,
        'heart.webp': 5,
      });
      expect(
        stickerPackHash(_claudeJson, {'heart.webp': 5, 'wave.webp': 10}),
        a,
        reason: 'Reihenfolge der Dateien egal',
      );
      expect(
        stickerPackHash(_claudeJson, {'wave.webp': 11, 'heart.webp': 5}),
        isNot(a),
      );
      expect(
        stickerPackHash(_claudeJson, {'wave.webp': 10, 'herz.webp': 5}),
        isNot(a),
      );
      expect(
        stickerPackHash('$_claudeJson ', {'wave.webp': 10, 'heart.webp': 5}),
        isNot(a),
      );
    });

    test('lädt Pakete aus den Assets', () async {
      final bundle = _FakeBundle({
        'assets/stickers/claude/pack.json': utf8.encode(_claudeJson),
        'assets/stickers/claude/wave.webp': Uint8List(3),
        'assets/stickers/claude/heart.webp': Uint8List(4),
        // Kaputtes Paket: fehlt, die anderen kommen trotzdem.
        'assets/stickers/kaputt/pack.json': utf8.encode('{'),
        'assets/sounds/x.ogg': Uint8List(1),
      });
      final packs = await loadBundledStickerPacks(bundle);
      expect(packs.map((p) => p.id), ['claude']);
      expect(packs.single.files.map((k, v) => MapEntry(k, v.length)), {
        'wave.webp': 3,
        'heart.webp': 4,
      });
    });
  });

  test('baut im.ponies.room_emotes nach MSC2545', () {
    final pack = BundledStickerPack.parse(_notoJson);
    final content = buildRoomEmotesContent(
      pack,
      {'smile.webp': Uri.parse('mxc://x/smile')},
      {'smile.webp': 1234},
    );
    expect(content, {
      'pack': {
        'display_name': 'Noto Animated Emoji',
        'avatar_url': 'mxc://x/smile',
        'usage': ['sticker'],
        'attribution': 'Google',
      },
      'images': {
        'smile': {
          'url': 'mxc://x/smile',
          'body': 'Lächeln',
          'info': {'w': 512, 'h': 512, 'mimetype': 'image/webp', 'size': 1234},
        },
      },
    });
    // Das SDK liest es als Sticker-Paket.
    final parsed = ImagePackContent.fromJson(content);
    expect(parsed.pack.usage, [ImagePackUsage.sticker]);
    expect(parsed.images['smile']!.url.toString(), 'mxc://x/smile');
  });

  group('im.ponies.emote_rooms', () {
    test('ergänzt, ohne Vorhandenes zu verlieren', () {
      final merged = mergeEmoteRooms(
        {
          'rooms': {
            '!eigen:x': {'': {}},
            '!sticker:x': {'claude': {}},
          },
          'sonstiges': 1,
        },
        '!sticker:x',
        ['claude', 'noto'],
      );
      expect(merged, {
        'rooms': {
          '!eigen:x': {'': {}},
          '!sticker:x': {'claude': {}, 'noto': {}},
        },
        'sonstiges': 1,
      });
    });

    test('ohne Account-Daten neu', () {
      expect(mergeEmoteRooms(null, '!s:x', ['claude']), {
        'rooms': {
          '!s:x': {'claude': {}},
        },
      });
    });

    test('null, wenn alles schon drinsteht', () {
      expect(
        mergeEmoteRooms(
          {
            'rooms': {
              '!s:x': {'claude': {}, 'noto': {}},
            },
          },
          '!s:x',
          ['claude'],
        ),
        isNull,
      );
    });
  });

  group('syncDefaultStickerPacks', () {
    late _FakeBackend backend;
    late List<LoadedStickerPack> packs;

    setUp(() {
      backend = _FakeBackend();
      packs = [
        _pack(_claudeJson, {'wave.webp': 10, 'heart.webp': 5}),
        _pack(_notoJson, {'smile.webp': 7}),
      ];
    });

    test('erster Start: Raum, Uploads, State, emote_rooms', () async {
      backend.data[emoteRoomsAccountDataType] = {
        'rooms': {
          '!eigen:x': {'': {}},
        },
      };
      await syncDefaultStickerPacks(backend, packs);

      expect(backend.roomsCreated, 1);
      expect(backend.uploads, ['wave.webp', 'heart.webp', 'smile.webp']);
      expect(backend.states.keys, [
        '!sticker1:x|im.ponies.room_emotes|claude',
        '!sticker1:x|im.ponies.room_emotes|noto',
      ]);
      final stored = backend.data[defaultStickersAccountDataType]!;
      expect(stored['room_id'], '!sticker1:x');
      expect((stored['packs'] as Map).keys, ['claude', 'noto']);
      expect(backend.data[emoteRoomsAccountDataType], {
        'rooms': {
          '!eigen:x': {'': {}},
          '!sticker1:x': {'claude': {}, 'noto': {}},
        },
      });
    });

    test('nichts geändert: keine Anfrage', () async {
      await syncDefaultStickerPacks(backend, packs);
      backend.resetCounters();

      await syncDefaultStickerPacks(backend, packs);
      expect(backend.roomsCreated, 0);
      expect(backend.uploads, isEmpty);
      expect(backend.states, isEmpty);
      expect(backend.accountDataWrites, 0);
    });

    test('geändertes Paket: nur dieses neu', () async {
      await syncDefaultStickerPacks(backend, packs);
      backend.resetCounters();

      packs[1] = _pack(_notoJson, {'smile.webp': 8});
      await syncDefaultStickerPacks(backend, packs);
      expect(backend.roomsCreated, 0);
      expect(backend.uploads, ['smile.webp']);
      expect(backend.states.keys, ['!sticker1:x|im.ponies.room_emotes|noto']);
    });

    test('Raum weg: neuer Raum, alles neu', () async {
      await syncDefaultStickerPacks(backend, packs);
      backend.joined.clear();
      backend.resetCounters();

      await syncDefaultStickerPacks(backend, packs);
      expect(backend.roomsCreated, 1);
      expect(backend.uploads, hasLength(3));
      expect(
        backend.data[defaultStickersAccountDataType]!['room_id'],
        '!sticker1:x',
      );
    });

    test(
      'Fehler in einem Paket: die anderen kommen, später nachholen',
      () async {
        backend.failUploadOf = 'heart.webp';
        await syncDefaultStickerPacks(backend, packs);
        expect(backend.states.keys, ['!sticker1:x|im.ponies.room_emotes|noto']);
        expect(
          (backend.data[emoteRoomsAccountDataType]!['rooms']
              as Map)['!sticker1:x'],
          {'noto': {}},
        );

        backend.failUploadOf = null;
        backend.resetCounters();
        await syncDefaultStickerPacks(backend, packs);
        expect(backend.uploads, ['wave.webp', 'heart.webp']);
        expect(
          (backend.data[emoteRoomsAccountDataType]!['rooms']
              as Map)['!sticker1:x'],
          {'noto': {}, 'claude': {}},
        );
      },
    );
  });

  group('Sticker-Raum versteckt', () {
    late Client client;
    setUpAll(() async {
      client = Client(
        'default_sticker_packs_test',
        database: await MatrixSdkDatabase.init(
          'default_sticker_packs_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    Room room(String id, {String? type, int count = 0}) {
      final r = Room(
        id: RoomId(id),
        client: client,
        notificationCount: count,
        membership: Membership.join,
      );
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomCreate,
          content: {'type': ?type},
          senderId: UserId('@me:x'),
          stateKey: '',
        ),
      );
      return r;
    }

    test('isStickerRoom erkennt den Raumtyp', () {
      expect(isStickerRoom(room('!s:x', type: stickerRoomType)), isTrue);
      expect(isStickerRoom(room('!g:x')), isFalse);
      expect(isStickerRoom(room('!sp:x', type: 'm.space')), isFalse);
    });

    test('nicht in der Personen-Chatliste', () {
      final sticker = room('!s:x', type: stickerRoomType);
      final group = room('!g:x');
      final index = PersonChatIndex.of(
        const ContactIndex([], []),
        rooms: [sticker, group],
      );
      expect(index.byRoomId.keys, ['!g:x']);
    });

    test('zählt nicht als ungelesen', () {
      final list = unreadMenuRooms([
        room('!s:x', type: stickerRoomType, count: 3),
        room('!g:x', count: 1),
      ]);
      expect(list.map((r) => r.roomId), ['!g:x']);
    });
  });
}
