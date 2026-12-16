import 'package:fluffychat/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';

/// Messenger (Sticker): eigene Sticker ins persönliche Paket holen, aus
/// Dateien oder von einem Link. Das Paket steht in den Account-Daten
/// [userEmotesType] und gilt in allen Chats; die Einstellungen
/// („Eigene Emojis und Sticker“, settings_emotes.dart) zeigen dasselbe Paket.
///
/// Anders als dort wird nichts zu JPEG: Sticker sind meist freigestellt und
/// brauchen ihre Transparenz. Große Bilder werden auf [maxStickerSide]
/// verkleinert (PNG, Fotos JPEG), Animationen bleiben, wie sie sind.

const userEmotesType = 'im.ponies.user_emotes';

/// Längste Seite eines hochgeladenen Stickers in Pixeln.
const maxStickerSide = 512;

/// Größte Datei, die von einem Link geladen wird.
const maxStickerDownloadBytes = 10 * 1024 * 1024;

typedef StickerImage = ({String name, Uint8List bytes});

/// Der Link aus der Eingabe, nur http und https; sonst null.
Uri? parseStickerLink(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  return uri;
}

/// Dateiname für ein Bild von [url]: der letzte Pfadteil, sonst „sticker“;
/// passt die Endung nicht zu [mimeType], kommt die richtige dazu.
String stickerFileNameFromUrl(Uri url, String mimeType) {
  final last = url.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
  final base = (last == null || last.trim().isEmpty) ? 'sticker' : last;
  final ext = extensionFromMime(mimeType);
  if (ext == null || lookupMimeType(base) == mimeType) return base;
  return '$base.$ext';
}

/// Lädt das Bild hinter [url]. Wirft einen deutschen Text, wenn dort kein
/// Bild liegt oder es zu groß ist.
Future<StickerImage> downloadStickerImage(
  L10n l10n,
  Uri url, {
  http.Client? httpClient,
}) async {
  final client = httpClient ?? http.Client();
  try {
    final response = await client.get(url);
    if (response.statusCode != 200) {
      throw l10n.stickerLinkHttpError(response.statusCode);
    }
    final bytes = response.bodyBytes;
    if (bytes.length > maxStickerDownloadBytes) {
      throw l10n.stickerTooLarge;
    }
    final mimeType =
        lookupMimeType('', headerBytes: bytes) ??
        response.headers['content-type']?.split(';').first.trim();
    if (bytes.isEmpty || mimeType == null || !mimeType.startsWith('image/')) {
      throw l10n.stickerLinkNoImage;
    }
    return (name: stickerFileNameFromUrl(url, mimeType), bytes: bytes);
  } finally {
    if (httpClient == null) client.close();
  }
}

/// Kurzname eines Stickers aus seinem Dateinamen: ohne Endung, Leerzeichen
/// zu `_`, eindeutig gegenüber [taken] (sonst `_2`, `_3` …).
String stickerCodeFor(String fileName, Set<String> taken) {
  final dot = fileName.lastIndexOf('.');
  final stem = (dot > 0 ? fileName.substring(0, dot) : fileName)
      .trim()
      .replaceAll(RegExp(r'[\s:]+'), '_');
  final base = stem.isEmpty ? 'sticker' : stem;
  if (!taken.contains(base)) return base;
  for (var i = 2; ; i++) {
    final code = '${base}_$i';
    if (!taken.contains(code)) return code;
  }
}

/// Anzeigegröße für `info.w`/`info.h`: die längere Seite 256, wie bei
/// „Sticker oder Emoji erstellen“.
({int w, int h}) stickerDisplaySize(int width, int height) {
  if (width >= height) {
    return (w: 256, h: (256 * height / width).round().clamp(1, 256));
  }
  return (w: (256 * width / height).round().clamp(1, 256), h: 256);
}

/// [content] des persönlichen Pakets mit [images] dazu; Name und andere
/// Felder des Pakets bleiben.
Map<String, Object?> withAddedStickers(
  Map<String, Object?>? content,
  Map<String, Map<String, Object?>> images,
) {
  final result = Map<String, Object?>.of(content ?? const {});
  final existing = result['images'];
  result['images'] = {
    if (existing is Map) ...existing.cast<String, Object?>(),
    ...images,
  };
  return result;
}

/// Ein Sticker, bereit zum Hochladen.
typedef PreparedSticker = ({
  Uint8List bytes,
  String mimeType,
  int? width,
  int? height,
});

/// Bringt [image] auf Sticker-Größe (längste Seite [maxStickerSide]):
/// Animationen und Bilder, die das Paket `image` nicht lesen kann, bleiben,
/// wie sie sind; verkleinert wird zu PNG (Transparenz), bei JPEG zu JPEG.
PreparedSticker prepareSticker(StickerImage image) {
  final bytes = image.bytes;
  final mimeType =
      lookupMimeType(image.name, headerBytes: bytes) ??
      'application/octet-stream';
  final decoder = img.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (decoder == null || info == null) {
    return (bytes: bytes, mimeType: mimeType, width: null, height: null);
  }
  final width = info.width;
  final height = info.height;
  final small = width <= maxStickerSide && height <= maxStickerSide;
  if (small || info.numFrames > 1) {
    return (bytes: bytes, mimeType: mimeType, width: width, height: height);
  }
  final decoded = decoder.decode(bytes, frame: 0);
  if (decoded == null) {
    return (bytes: bytes, mimeType: mimeType, width: width, height: height);
  }
  final resized = width >= height
      ? img.copyResize(
          decoded,
          width: maxStickerSide,
          interpolation: img.Interpolation.average,
        )
      : img.copyResize(
          decoded,
          height: maxStickerSide,
          interpolation: img.Interpolation.average,
        );
  final jpeg = mimeType == 'image/jpeg';
  return (
    bytes: jpeg ? img.encodeJpg(resized, quality: 88) : img.encodePng(resized),
    mimeType: jpeg ? 'image/jpeg' : 'image/png',
    width: resized.width,
    height: resized.height,
  );
}

/// Lädt [images] hoch und legt sie ins persönliche Paket von [client].
/// Gibt die Zahl der neuen Sticker zurück. Die Account-Daten werden auch
/// gleich lokal gesetzt, damit die Auswahl sie ohne Warten auf den nächsten
/// Sync zeigt.
Future<int> addUserStickers(
  Client client,
  List<StickerImage> images, {
  void Function(double? progress)? onProgress,
}) async {
  if (images.isEmpty) return 0;
  final current = client.accountData[userEmotesType]?.content;
  final taken = {...?(current?['images'] as Map?)?.keys.whereType<String>()};
  final added = <String, Map<String, Object?>>{};
  for (final (i, image) in images.indexed) {
    onProgress?.call(i / images.length);
    final sticker = await compute(prepareSticker, image);
    final uri = await client.uploadContent(
      sticker.bytes,
      filename: image.name,
      contentType: sticker.mimeType,
    );
    final code = stickerCodeFor(image.name, taken);
    taken.add(code);
    final width = sticker.width;
    final height = sticker.height;
    final size = width != null && height != null
        ? stickerDisplaySize(width, height)
        : null;
    added[code] = {
      'url': uri.toString(),
      'info': {
        'mimetype': sticker.mimeType,
        'size': sticker.bytes.length,
        if (size != null) 'w': size.w,
        if (size != null) 'h': size.h,
      },
    };
  }
  onProgress?.call(1);
  final content = withAddedStickers(current, added);
  await client.setAccountData(client.userID!, userEmotesType, content);
  client.accountData[userEmotesType] = BasicEvent(
    type: userEmotesType,
    content: content,
  );
  return added.length;
}
