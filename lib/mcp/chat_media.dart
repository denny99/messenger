import 'dart:io';
import 'dart:typed_data';

import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'mcp_protocol.dart';

/// Bis zu welcher Größe get_media Bilder und PDFs direkt an Claude gibt.
abstract final class ChatMediaLimits {
  /// Bilder bis 3,5 MB: als base64 bleiben sie unter den 5 MB, die die
  /// Claude-API je Bild annimmt.
  static const inlineImageBytes = 3584 * 1024;

  /// PDFs bis 8 MB werden eingebettet, größere nur gespeichert.
  static const inlinePdfBytes = 8 * 1024 * 1024;

  /// Unterordner im Downloads-Ordner für gespeicherte Anhänge.
  static const folderName = 'Omnigram';
}

/// Wie get_media einen Anhang liefert.
enum ChatMediaKind {
  /// Als Bild, das Claude sieht (Bilder, Sticker, Bilddateien).
  image,

  /// Eingebettet als PDF und zusätzlich gespeichert.
  pdf,

  /// Nur gespeichert, Claude bekommt den Pfad.
  file,
}

/// Welche Fassung eines Bildes Claude sieht.
enum ChatImageSource { original, thumbnail, tooLarge }

/// Nachrichten mit Anhang, die get_media holen kann: Bild, Sticker, Datei,
/// Video und Audio.
bool isMediaEvent(Event event) {
  if (event.redacted || !event.hasAttachment) return false;
  if (event.type == EventTypes.Sticker) return true;
  return event.type == EventTypes.Message &&
      const {
        MessageTypes.Image,
        MessageTypes.Video,
        MessageTypes.Audio,
        MessageTypes.File,
      }.contains(event.messageType);
}

/// Der Dateiname eines Anhangs: das Feld filename, sonst body.
String mediaFileName(Event event) {
  final filename = event.content.tryGet<String>('filename');
  if (filename != null && filename.trim().isNotEmpty) return filename;
  return event.body;
}

/// Die Bildunterschrift: body, wenn daneben ein eigener Dateiname steht.
String? mediaCaption(Event event) {
  final filename = event.content.tryGet<String>('filename');
  if (filename == null || filename.isEmpty || filename == event.body) {
    return null;
  }
  return event.body.trim().isEmpty ? null : event.body;
}

/// Was read_messages zu einer Nachricht mit Anhang angibt, damit Claude
/// weiß, dass get_media ihn holen kann. Null bei allem ohne Anhang.
Map<String, Object?>? mediaInfo(Event event) {
  if (!isMediaEvent(event)) return null;
  final mimetype = event.attachmentMimetype;
  final size = event.infoMap.tryGet<int>('size');
  return {
    'filename': mediaFileName(event),
    if (mimetype.isNotEmpty) 'mimetype': mimetype,
    'size': ?size,
    'has_thumbnail': event.hasThumbnail,
  };
}

/// Bildformate, die Claude direkt lesen kann.
const inlineImageTypes = {'image/jpeg', 'image/png', 'image/gif', 'image/webp'};

/// Wie get_media den Anhang liefert, nach Nachrichtentyp, MIME-Typ und
/// Dateiname. Bilder, die als Datei geschickt wurden (WhatsApp „Dokument“),
/// gehen auch als Bild.
ChatMediaKind mediaKind({
  required String messageType,
  required String mimeType,
  required String filename,
}) {
  if (messageType == MessageTypes.Image ||
      messageType == MessageTypes.Sticker) {
    return ChatMediaKind.image;
  }
  if (messageType == MessageTypes.File) {
    final mime = mimeType.toLowerCase();
    if (mime == 'application/pdf' ||
        p.extension(filename).toLowerCase() == '.pdf') {
      return ChatMediaKind.pdf;
    }
    if (inlineImageTypes.contains(mime)) return ChatMediaKind.image;
  }
  return ChatMediaKind.file;
}

/// Das Original bis [ChatMediaLimits.inlineImageBytes], sonst das
/// Vorschaubild, wenn es eins gibt. Bei unbekannter Größe erst das Original
/// laden und dann mit seiner echten Größe noch einmal fragen.
ChatImageSource chooseImageSource({
  required int? size,
  required bool hasThumbnail,
}) {
  if (size == null || size <= ChatMediaLimits.inlineImageBytes) {
    return ChatImageSource.original;
  }
  return hasThumbnail ? ChatImageSource.thumbnail : ChatImageSource.tooLarge;
}

/// Der echte Bildtyp aus den ersten Bytes, null bei Formaten, die Claude
/// nicht lesen kann (HEIC, TIFF, animierte Sticker …). Die Angabe des
/// Absenders stimmt nicht immer, die API prüft aber die Bytes.
String? sniffImageMimeType(Uint8List bytes) {
  bool at(int offset, List<int> signature) {
    if (bytes.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (at(0, const [0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  if (at(0, 'GIF87a'.codeUnits) || at(0, 'GIF89a'.codeUnits)) {
    return 'image/gif';
  }
  if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'image/webp';
  return null;
}

/// Ein Dateiname ohne Pfad und ohne Zeichen, die Finder oder Windows
/// stören; fehlt die Endung, kommt sie aus dem MIME-Typ, damit sich die
/// Datei öffnen lässt.
String safeFileName(String name, {String mimeType = ''}) {
  var base = name.split(RegExp(r'[/\\]')).last;
  base = base
      .replaceAll(RegExp(r'[\x00-\x1f:*?"<>|]'), '_')
      .trim()
      .replaceFirst(RegExp(r'^\.+'), '')
      .trim();
  if (base.isEmpty) base = 'file';
  var extension = p.extension(base);
  if (extension.isEmpty && mimeType.isNotEmpty) {
    final fromMime = extensionFromMime(mimeType);
    if (fromMime != null) {
      extension = '.$fromMime';
      base = '$base$extension';
    }
  }
  if (base.length > 150) {
    base = '${base.substring(0, 150 - extension.length).trim()}$extension';
  }
  return base;
}

/// [name], oder „name (2).ext“, „name (3).ext“ …, wenn es ihn schon gibt.
String uniqueFileName(String name, bool Function(String candidate) exists) {
  if (!exists(name)) return name;
  final extension = p.extension(name);
  final stem = name.substring(0, name.length - extension.length);
  for (var i = 2; ; i++) {
    final candidate = '$stem ($i)$extension';
    if (!exists(candidate)) return candidate;
  }
}

/// Speichert [bytes] unter einem freien Namen in [folder] und legt den
/// Ordner bei Bedarf an.
Future<File> saveMediaFile(
  Directory folder,
  String filename,
  Uint8List bytes,
) async {
  await folder.create(recursive: true);
  final name = uniqueFileName(
    filename,
    (candidate) => File(p.join(folder.path, candidate)).existsSync(),
  );
  return File(p.join(folder.path, name)).writeAsBytes(bytes, flush: true);
}

/// ~/Downloads/Omnigram. In der Sandbox liefert path_provider den Ordner im
/// Container (`…/Containers/<id>/Data/Downloads`), einen Link auf den echten
/// Downloads-Ordner (Recht files.downloads.read-write). Aufgelöst bekommt
/// Claude einen Pfad, den es selbst öffnen kann.
Future<Directory> mediaDownloadFolder() async {
  Directory? downloads;
  try {
    downloads = await getDownloadsDirectory();
  } catch (e) {
    throw McpToolException('No Downloads folder on this device: $e');
  }
  if (downloads == null) {
    throw const McpToolException('No Downloads folder on this device.');
  }
  var path = downloads.path;
  try {
    path = await downloads.resolveSymbolicLinks();
  } on FileSystemException catch (_) {
    // Noch nicht angelegt oder nicht lesbar: der Pfad aus path_provider.
  }
  return Directory(p.join(path, ChatMediaLimits.folderName));
}

/// Lädt und entschlüsselt einen Anhang (oder sein Vorschaubild).
typedef MediaDownload =
    Future<MatrixFile> Function(Event event, {required bool thumbnail});

Future<MatrixFile> _sdkDownload(Event event, {required bool thumbnail}) =>
    event.downloadAndDecryptAttachment(getThumbnail: thumbnail);

/// get_media: holt die Nachricht [eventId] aus [room] und gibt ihren Anhang
/// über [deliverChatMedia] an Claude.
Future<McpToolResult> getChatMedia(
  Room room,
  String eventId, {
  bool save = false,
}) async {
  final event = await room.getEventById(EventId(eventId));
  if (event == null || (event.roomId != null && event.roomId != room.id)) {
    throw McpToolException('Event $eventId not found in this room.');
  }
  return deliverChatMedia(event, save: save);
}

/// Lädt den Anhang von [event], entschlüsselt ihn und gibt ihn Claude als
/// Bild, als eingebettetes PDF oder als gespeicherte Datei. [folder] und
/// [download] sind für Tests austauschbar.
Future<McpToolResult> deliverChatMedia(
  Event event, {
  bool save = false,
  Future<Directory> Function() folder = mediaDownloadFolder,
  MediaDownload download = _sdkDownload,
}) async {
  if (event.redacted) {
    throw const McpToolException('This message was deleted.');
  }
  if (event.type == EventTypes.Encrypted) {
    throw const McpToolException(
      'This message could not be decrypted (keys missing).',
    );
  }
  if (!isMediaEvent(event)) {
    throw const McpToolException(
      'This message has no image, sticker, file, video or audio. Use '
      'read_messages to find messages with a media object.',
    );
  }
  final filename = mediaFileName(event);
  final mimeType = event.attachmentMimetype;
  final info = <String, Object?>{
    'event_id': event.eventId,
    'filename': filename,
    'caption': ?mediaCaption(event),
    if (mimeType.isNotEmpty) 'mimetype': mimeType,
  };
  final saveName = safeFileName(filename, mimeType: mimeType);
  final media = _ChatMedia(event, info, saveName, folder, download);
  return switch (mediaKind(
    messageType: event.messageType,
    mimeType: mimeType,
    filename: filename,
  )) {
    ChatMediaKind.image => media.image(save: save),
    ChatMediaKind.pdf => media.pdf(),
    ChatMediaKind.file => media.file(),
  };
}

class _ChatMedia {
  final Event event;
  final Map<String, Object?> info;
  final String saveName;
  final Future<Directory> Function() folder;
  final MediaDownload download;

  _ChatMedia(this.event, this.info, this.saveName, this.folder, this.download);

  Future<McpToolResult> image({required bool save}) async {
    final hasThumbnail = event.hasThumbnail;
    final declared = event.infoMap.tryGet<int>('size');
    var source = chooseImageSource(size: declared, hasThumbnail: hasThumbnail);
    MatrixFile? original;
    if (source == ChatImageSource.original || save) {
      original = await _download();
      source = chooseImageSource(
        size: original.bytes.length,
        hasThumbnail: hasThumbnail,
      );
    }
    info['size'] = original?.bytes.length ?? declared;

    Uint8List? shown;
    String? shownType;
    var version = 'none';
    String? note;
    if (source == ChatImageSource.original) {
      final type = sniffImageMimeType(original!.bytes);
      if (type != null) {
        shown = original.bytes;
        shownType = type;
        version = 'original';
      } else {
        final declaredType = info['mimetype'];
        note = declaredType == null
            ? 'The image format cannot be shown directly.'
            : 'The image format ($declaredType) cannot be shown directly.';
      }
    } else {
      note = 'The original is larger than 3.5 MB.';
    }
    if (shown == null && hasThumbnail) {
      try {
        final thumbnail = await _download(thumbnail: true);
        final type = sniffImageMimeType(thumbnail.bytes);
        if (type != null &&
            thumbnail.bytes.length <= ChatMediaLimits.inlineImageBytes) {
          shown = thumbnail.bytes;
          shownType = type;
          version = 'thumbnail';
          note = '$note Showing the smaller preview thumbnail instead.';
        }
      } on McpToolException catch (e) {
        note = '$note The preview thumbnail failed: ${e.message}';
      }
    }

    if (save) {
      info['saved_path'] = (await _save(original!.bytes)).path;
    }
    info['shown'] = version;
    if (note != null) {
      if (version == 'none') note = '$note It cannot be shown.';
      note = save
          ? '$note The original was saved to saved_path.'
          : '$note Call get_media with save: true to save the original as '
                'a file.';
      info['note'] = note;
    }
    return McpToolResult.json(
      info,
      attachments: [if (shown != null) McpImageContent(shown, shownType!)],
    );
  }

  Future<McpToolResult> pdf() async {
    final file = await _download();
    final saved = await _save(file.bytes);
    info['size'] = file.bytes.length;
    info['saved_path'] = saved.path;
    final embed = file.bytes.length <= ChatMediaLimits.inlinePdfBytes;
    if (!embed) {
      info['note'] =
          'The PDF is larger than 8 MB, so it is not embedded. Open it from '
          'saved_path.';
    }
    return McpToolResult.json(
      info,
      attachments: [
        if (embed)
          McpResourceContent(
            uri: Uri.file(saved.path).toString(),
            mimeType: 'application/pdf',
            bytes: file.bytes,
          ),
      ],
    );
  }

  Future<McpToolResult> file() async {
    final file = await _download();
    final saved = await _save(file.bytes);
    info['size'] = file.bytes.length;
    info['saved_path'] = saved.path;
    return McpToolResult.json(info);
  }

  Future<File> _save(Uint8List bytes) async {
    try {
      return await saveMediaFile(await folder(), saveName, bytes);
    } on FileSystemException catch (e) {
      throw McpToolException('Could not save the file: $e');
    }
  }

  Future<MatrixFile> _download({bool thumbnail = false}) async {
    try {
      return await download(event, thumbnail: thumbnail);
    } catch (e) {
      throw McpToolException(
        'Could not download the ${thumbnail ? 'preview thumbnail' : 'file'}: '
        '$e',
      );
    }
  }
}
