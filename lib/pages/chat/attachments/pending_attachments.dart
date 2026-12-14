import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:mime/mime.dart';

/// How an attachment in the tray above the input is shown.
enum AttachmentKind { image, video, audio, file }

/// The mime type of [file]: the one it carries, else guessed from its name
/// or path.
String? attachmentMimeType(XFile file) {
  final mimeType = file.mimeType;
  if (mimeType != null && mimeType.isNotEmpty) return mimeType;
  if (file.name.isNotEmpty) return lookupMimeType(file.name);
  if (file.path.isNotEmpty) return lookupMimeType(file.path);
  return null;
}

AttachmentKind attachmentKindOfMimeType(String? mimeType) =>
    switch (mimeType?.split('/').first) {
      'image' => AttachmentKind.image,
      'video' => AttachmentKind.video,
      'audio' => AttachmentKind.audio,
      _ => AttachmentKind.file,
    };

AttachmentKind attachmentKindOf(XFile file) =>
    attachmentKindOfMimeType(attachmentMimeType(file));

/// The text that goes out as the caption of the single attachment (Matrix
/// v1.10: caption in `body`, file name in `filename`), or null when the text
/// has to be sent as its own message: several attachments, no text, or a
/// `/command`.
String? attachmentCaption({
  required int attachmentCount,
  required String text,
}) {
  final caption = text.trim();
  if (attachmentCount != 1 || caption.isEmpty || caption.startsWith('/')) {
    return null;
  }
  return caption;
}

/// A file from memory that keeps its [name] on every platform: on native
/// platforms `XFile` takes the name from `path` and ignores `name`, on the web
/// it is the other way round.
XFile namedXFileFromData(
  Uint8List bytes, {
  required String name,
  String? mimeType,
}) => XFile.fromData(
  bytes,
  mimeType: mimeType,
  name: name,
  path: name,
  length: bytes.length,
);

/// An image from the clipboard as a file with a name and mime type, so the
/// sent event gets a proper file name instead of an empty one.
XFile imageXFileFromBytes(Uint8List bytes, {DateTime? now}) {
  final mimeType = lookupMimeType('', headerBytes: bytes) ?? 'image/png';
  final extension = extensionFromMime(mimeType) ?? 'png';
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return namedXFileFromData(
    bytes,
    name: 'image_$stamp.$extension',
    mimeType: mimeType,
  );
}
