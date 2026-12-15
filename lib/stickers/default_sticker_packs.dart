// Messenger: mitgelieferte Sticker-Pakete.
//
// Die App bringt unter `assets/stickers/<paket>/` fertige Sticker-Pakete mit
// (je Ordner eine `pack.json` und 512×512-WebP-Dateien). Damit sie im
// Sticker-Picker erscheinen wie jedes andere Matrix-Bildpaket (MSC2545),
// lädt die App sie einmal je Konto in einen privaten, versteckten Raum
// („Sticker“, Raumtyp [stickerRoomType]) und trägt ihn in die Account-Daten
// `im.ponies.emote_rooms` ein. `Room.getImagePacks` liest sie von dort.
//
// Welche Pakete schon oben sind, steht in den Account-Daten
// [defaultStickersAccountDataType]: `{"room_id": …, "packs": {<id>: <hash>}}`.
// Ein Paket wird nur neu hochgeladen, wenn sich sein Hash
// ([stickerPackHash]) geändert hat.

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

/// Raumtyp (`creation_content.type`) des Sticker-Raums.
const stickerRoomType = 'de.deltastone.sticker_room';

/// Account-Daten mit Raum und Hashes der hochgeladenen Pakete.
const defaultStickersAccountDataType = 'de.deltastone.default_stickers';

/// MSC2545: Bildpaket als State-Event eines Raums (State-Key = Paket-ID).
const roomEmotesEventType = 'im.ponies.room_emotes';

/// MSC2545: Räume, deren Bildpakete überall gelten.
const emoteRoomsAccountDataType = 'im.ponies.emote_rooms';

/// Ordner der mitgelieferten Pakete in den Assets.
const stickerAssetsFolder = 'assets/stickers';

const _stickerSize = 512;
const _stickerMimetype = 'image/webp';

/// Ob [room] der versteckte Raum mit den mitgelieferten Stickern ist. Er
/// steht nirgends in der Oberfläche (Chatliste, Suche, Teilen, Zähler).
bool isStickerRoom(Room room) =>
    room.getState(EventTypes.RoomCreate)?.content.tryGet<String>('type') ==
    stickerRoomType;

/// Ein Sticker aus einer `pack.json`.
class BundledSticker {
  final String key;
  final String body;
  final String file;

  const BundledSticker({
    required this.key,
    required this.body,
    required this.file,
  });

  factory BundledSticker.fromJson(Map<String, Object?> json) => BundledSticker(
    key: json['key'] as String,
    body: json['body'] as String? ?? json['key'] as String,
    file: json['file'] as String,
  );
}

/// Inhalt einer `pack.json`.
class BundledStickerPack {
  final String id;
  final String displayName;
  final String? avatar;
  final String? attribution;
  final String? license;
  final List<BundledSticker> stickers;

  const BundledStickerPack({
    required this.id,
    required this.displayName,
    required this.stickers,
    this.avatar,
    this.attribution,
    this.license,
  });

  factory BundledStickerPack.fromJson(Map<String, Object?> json) =>
      BundledStickerPack(
        id: json['id'] as String,
        displayName: json['display_name'] as String? ?? json['id'] as String,
        avatar: json['avatar'] as String?,
        attribution: json['attribution'] as String?,
        license: json['license'] as String?,
        stickers: [
          for (final s in (json['stickers'] as List? ?? const []))
            BundledSticker.fromJson(Map<String, Object?>.from(s as Map)),
        ],
      );

  static BundledStickerPack parse(String packJson) =>
      BundledStickerPack.fromJson(
        Map<String, Object?>.from(jsonDecode(packJson) as Map),
      );

  /// Alle Dateien des Pakets (Sticker und Paketbild), jede einmal.
  List<String> get files =>
      {for (final s in stickers) s.file, ?avatar}.toList();
}

/// Ein Paket mit seiner `pack.json` (Text) und den Bytes seiner Dateien.
class LoadedStickerPack {
  final BundledStickerPack pack;
  final String packJson;
  final Map<String, Uint8List> files;

  LoadedStickerPack(this.pack, this.packJson, this.files);

  String get id => pack.id;

  late final String hash = stickerPackHash(packJson, {
    for (final e in files.entries) e.key: e.value.length,
  });
}

/// Hash über `pack.json` und Namen und Größen der Dateien. Ändert sich ein
/// Sticker (andere Größe), ein Text oder die Liste, ändert sich der Hash.
String stickerPackHash(String packJson, Map<String, int> fileSizes) {
  final names = fileSizes.keys.toList()..sort();
  final buffer = StringBuffer(packJson);
  for (final name in names) {
    buffer.write('\n$name:${fileSizes[name]}');
  }
  return sha256.convert(utf8.encode(buffer.toString())).toString();
}

/// Inhalt des State-Events `im.ponies.room_emotes` für [pack]; [urls] sind
/// die hochgeladenen mxc-URIs je Datei, [sizes] die Dateigrößen.
Map<String, Object?> buildRoomEmotesContent(
  BundledStickerPack pack,
  Map<String, Uri> urls,
  Map<String, int> sizes,
) => {
  'pack': {
    'display_name': pack.displayName,
    if (pack.avatar != null && urls[pack.avatar] != null)
      'avatar_url': urls[pack.avatar].toString(),
    'usage': ['sticker'],
    if (pack.attribution != null) 'attribution': pack.attribution,
  },
  'images': {
    for (final sticker in pack.stickers)
      if (urls[sticker.file] != null)
        sticker.key: {
          'url': urls[sticker.file].toString(),
          'body': sticker.body,
          'info': {
            'w': _stickerSize,
            'h': _stickerSize,
            'mimetype': _stickerMimetype,
            if (sizes[sticker.file] != null) 'size': sizes[sticker.file],
          },
        },
  },
};

/// [current] (`im.ponies.emote_rooms`) mit [roomId] und den Paketen
/// [packIds]. Vorhandene Einträge bleiben. Null, wenn schon alles drinsteht.
Map<String, Object?>? mergeEmoteRooms(
  Map<String, Object?>? current,
  String roomId,
  Iterable<String> packIds,
) {
  final rooms = Map<String, Object?>.from(
    (current?['rooms'] as Map?) ?? const {},
  );
  final existing = rooms[roomId];
  final entry = Map<String, Object?>.from(
    existing is Map ? existing : const {},
  );
  var changed = existing is! Map;
  for (final id in packIds) {
    if (entry.containsKey(id)) continue;
    entry[id] = <String, Object?>{};
    changed = true;
  }
  if (!changed) return null;
  rooms[roomId] = entry;
  return {...?current, 'rooms': rooms};
}

/// Was [syncDefaultStickerPacks] vom Matrix-Konto braucht; im Test durch
/// eine Attrappe ersetzt.
abstract class StickerPackBackend {
  Map<String, Object?>? accountData(String type);
  Future<void> setAccountData(String type, Map<String, Object?> content);

  /// Ob das Konto im Raum [roomId] ist.
  bool hasJoinedRoom(String roomId);

  /// Legt den privaten Sticker-Raum an und liefert seine ID.
  Future<String> createStickerRoom();
  Future<Uri> upload(Uint8List bytes, String filename);
  Future<void> setRoomState(
    String roomId,
    String type,
    String stateKey,
    Map<String, Object?> content,
  );
}

class ClientStickerPackBackend implements StickerPackBackend {
  final Client client;
  ClientStickerPackBackend(this.client);

  @override
  Map<String, Object?>? accountData(String type) =>
      client.accountData[type]?.content;

  @override
  Future<void> setAccountData(String type, Map<String, Object?> content) =>
      client.setAccountData(client.userID!, type, content);

  @override
  bool hasJoinedRoom(String roomId) =>
      client.getRoomById(RoomId(roomId))?.membership == Membership.join;

  @override
  Future<String> createStickerRoom() async {
    // Privat, nur man selbst, ohne Verschlüsselung (State-Events sind ohnehin
    // unverschlüsselt; die Pakete sollen einfacher State bleiben).
    final roomId = await client.createRoom(
      name: 'Sticker',
      preset: CreateRoomPreset.privateChat,
      visibility: Visibility.private,
      creationContent: {'type': stickerRoomType},
    );
    return roomId;
  }

  @override
  Future<Uri> upload(Uint8List bytes, String filename) => client.uploadContent(
    bytes,
    filename: filename,
    contentType: _stickerMimetype,
  );

  @override
  Future<void> setRoomState(
    String roomId,
    String type,
    String stateKey,
    Map<String, Object?> content,
  ) => client.setRoomStateWithKey(RoomId(roomId), type, stateKey, content);
}

/// Liest alle Pakete unter [stickerAssetsFolder] aus [bundle]. Ein Paket,
/// das sich nicht lesen lässt, fehlt (mit Log), die anderen kommen.
Future<List<LoadedStickerPack>> loadBundledStickerPacks([
  AssetBundle? bundle,
]) async {
  bundle ??= rootBundle;
  final manifest = await AssetManifest.loadFromAssetBundle(bundle);
  final packJsonPaths =
      manifest
          .listAssets()
          .where(
            (a) =>
                a.startsWith('$stickerAssetsFolder/') &&
                a.endsWith('/pack.json') &&
                '/'.allMatches(a).length == 3,
          )
          .toList()
        ..sort();
  final packs = <LoadedStickerPack>[];
  for (final path in packJsonPaths) {
    final folder = path.substring(0, path.lastIndexOf('/'));
    try {
      final packJson = await bundle.loadString(path, cache: false);
      final pack = BundledStickerPack.parse(packJson);
      final files = <String, Uint8List>{};
      for (final file in pack.files) {
        final data = await bundle.load('$folder/$file');
        files[file] = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
      }
      packs.add(LoadedStickerPack(pack, packJson, files));
    } catch (e, s) {
      Logs().w('Sticker-Paket $path nicht gelesen', e, s);
    }
  }
  return packs;
}

/// Bringt [packs] auf den Stand im Konto: Raum finden oder anlegen, jedes
/// geänderte Paket hochladen, den Raum in `im.ponies.emote_rooms` eintragen.
/// Ohne Änderung keine Anfrage. Fehler eines Pakets halten die anderen nicht
/// auf; Fehler beim Anlegen des Raums werfen.
Future<void> syncDefaultStickerPacks(
  StickerPackBackend backend,
  List<LoadedStickerPack> packs,
) async {
  if (packs.isEmpty) return;
  final stored = backend.accountData(defaultStickersAccountDataType);
  var roomId = stored?['room_id'] as String?;
  var hashes = <String, Object?>{
    ...?(stored?['packs'] as Map?)?.cast<String, Object?>(),
  };

  if (roomId == null || !backend.hasJoinedRoom(roomId)) {
    roomId = await backend.createStickerRoom();
    hashes = {};
    // Sofort merken, damit ein Abbruch keinen zweiten Raum anlegt.
    await backend.setAccountData(defaultStickersAccountDataType, {
      'room_id': roomId,
      'packs': hashes,
    });
  }

  for (final loaded in packs) {
    final hash = loaded.hash;
    if (hashes[loaded.id] == hash) continue;
    try {
      final urls = <String, Uri>{};
      // Nacheinander, nicht parallel.
      for (final entry in loaded.files.entries) {
        urls[entry.key] = await backend.upload(entry.value, entry.key);
      }
      await backend.setRoomState(
        roomId,
        roomEmotesEventType,
        loaded.id,
        buildRoomEmotesContent(loaded.pack, urls, {
          for (final e in loaded.files.entries) e.key: e.value.length,
        }),
      );
      hashes[loaded.id] = hash;
      await backend.setAccountData(defaultStickersAccountDataType, {
        'room_id': roomId,
        'packs': hashes,
      });
      Logs().i('Sticker-Paket ${loaded.id} hochgeladen');
    } catch (e, s) {
      Logs().w('Sticker-Paket ${loaded.id} nicht hochgeladen', e, s);
    }
  }

  final merged = mergeEmoteRooms(
    backend.accountData(emoteRoomsAccountDataType),
    roomId,
    packs.map((p) => p.id).where(hashes.containsKey),
  );
  if (merged != null) {
    await backend.setAccountData(emoteRoomsAccountDataType, merged);
  }
}

final _started = <Client>{};

/// Einmal je App-Start und Konto: die mitgelieferten Sticker-Pakete
/// hochladen, falls nötig. Wartet selbst auf den ersten Sync. Fehler landen
/// im Log, der Start wartet nie darauf.
Future<void> ensureDefaultStickerPacks(Client client) async {
  if (!_started.add(client)) return;
  try {
    await client.roomsLoading;
    await client.accountDataLoading;
    if (client.prevBatch == null) {
      await client.onSyncStatus.stream.firstWhere(
        (status) => status.status == SyncStatus.finished,
      );
    }
    if (!client.isLogged()) return;
    final packs = await loadBundledStickerPacks();
    await syncDefaultStickerPacks(ClientStickerPackBackend(client), packs);
  } catch (e, s) {
    Logs().w('Mitgelieferte Sticker nicht eingerichtet', e, s);
    // Beim nächsten Aufruf (etwa neuer Chatlisten-Aufbau) erneut versuchen.
    _started.remove(client);
  }
}
