import 'package:async/async.dart' show Result;
import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/mail_batch.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:fluffychat/utils/localized_exception_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:fluffychat/utils/other_party_can_receive.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/resize_video.dart';
import 'package:fluffychat/utils/start_push_foreground_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' hide Result;

/// Images smaller than 20 kB don't need compression.
const int _minSizeToCompress = 20 * 1000;

/// Sends [files] to [room], one event per file, the way the send-file dialog
/// always did: videos are thumbnailed and (with [compress]) shrunk on mobile,
/// images are shrunk to 1600 px with [compress], `room.sendFileEvent` adds
/// thumbnails, blurhash and encryption. A rate limit is waited out once.
///
/// [caption] goes into `body` of the last file (Matrix v1.10 captions; the
/// file name stays in `filename`), [inReplyTo] onto the first.
///
/// Messenger: [extraContent] goes into every file event (e.g. the
/// „Nach dem Lesen löschen“ mark).
///
/// Messenger (Mail): with [mailBatchId] and more than one file, every file
/// event carries the mail-batch mark (see `mail_batch.dart`), so the mail
/// bridge sends all of them as one mail.
///
/// Does not ask the trust-user question: callers run
/// `showTrustUserInRoomDialog` first. Throws on errors such as a file that is
/// too big or a room whose other party cannot receive messages.
Future<void> sendAttachments({
  required BuildContext context,
  required Room room,
  required List<XFile> files,
  bool compress = true,
  String? caption,
  Event? inReplyTo,
  String? threadRootEventId,
  String? threadLastEventId,
  Map<String, Object?>? extraContent,
  String? mailBatchId,
}) async {
  if (files.isEmpty) return;
  final l10n = L10n.of(context);
  final scaffoldMessenger = ScaffoldMessenger.of(context);

  if (ForegroundServices.platformSupported) {
    await ForegroundServices.startService('send_files');
  } else {
    scaffoldMessenger.showLoadingSnackBar(
      l10n.sendingFilesDoNotExit(files.length),
    );
  }
  try {
    if (!room.otherPartyCanReceiveMessages) {
      throw OtherPartyCanNotReceiveMessages();
    }
    final clientConfig = await Result.capture(room.client.getConfig());
    final maxUploadSize =
        clientConfig.asValue?.value.mUploadSize ?? 100 * 1000 * 1000;

    for (var i = 0; i < files.length; i++) {
      final xfile = files[i];
      final MatrixFile file;
      MatrixImageFile? thumbnail;
      final mimeType = attachmentMimeType(xfile);
      final isVideo = mimeType != null && mimeType.startsWith('video');

      if (PlatformInfos.isMobile && isVideo) {
        thumbnail = await xfile.getVideoThumbnail();
        final lengthResult = await Result.capture(xfile.length());
        final length = lengthResult.asValue?.value;
        scaffoldMessenger.clearSnackBars();
        scaffoldMessenger.showLoadingSnackBar(l10n.compressingVideo);
        file = await xfile.getVideoInfo(
          compress: length != null && length > _minSizeToCompress && compress,
        );
        scaffoldMessenger.clearSnackBars();
        if (!ForegroundServices.platformSupported) {
          scaffoldMessenger.showLoadingSnackBar(
            l10n.sendingFilesDoNotExit(files.length),
          );
        }
      } else {
        file = MatrixFile(
          bytes: await xfile.readAsBytes(),
          name: xfile.name,
          mimeType: mimeType,
        ).detectFileType;
      }

      if (file.bytes.length > maxUploadSize) {
        throw FileTooBigMatrixException(file.bytes.length, maxUploadSize);
      }

      final label = i == files.length - 1 ? caption?.trim() : null;
      final batch = mailBatchId == null
          ? null
          : mailBatchPart(id: mailBatchId, index: i, count: files.length);
      Future<String?> sendFile() => room.sendFileEvent(
        file,
        thumbnail: thumbnail,
        inReplyTo: i == 0 ? inReplyTo : null,
        shrinkImageMaxDimension: compress ? 1600 : null,
        extraContent: {
          ...?extraContent,
          if (label != null && label.isNotEmpty) 'body': label,
          mailBatchContentKey: ?batch,
        },
        threadRootEventId: threadRootEventId == null
            ? null
            : EventId(threadRootEventId),
        threadLastEventId: threadLastEventId == null
            ? null
            : EventId(threadLastEventId),
      );

      try {
        await sendFile();
      } on MatrixException catch (e) {
        final retryAfterMs = e.retryAfterMs;
        if (e.error != MatrixError.M_LIMIT_EXCEEDED || retryAfterMs == null) {
          rethrow;
        }
        await Future.delayed(Duration(milliseconds: retryAfterMs + 1000));
        await sendFile();
      }
    }
  } finally {
    if (ForegroundServices.platformSupported) {
      await ForegroundServices.stopService('send_files');
    } else {
      scaffoldMessenger.clearSnackBars();
    }
  }
}

/// Sends the attachments of the tray and then the text typed with them.
///
/// With exactly one attachment the text becomes its caption (see
/// [attachmentCaption]) unless [allowCaption] is false (e.g. while editing);
/// otherwise [sendText] runs after the files, also when they failed, so the
/// typed text is never lost. [inReplyTo] goes with the caption or, without
/// text, with the first file; with separate text, [sendText] carries it.
/// Errors are shown as a snack bar.
///
/// Messenger (Mail): with [mailBatch] (a mail chat) the text becomes the
/// caption of the last file also with several files, and the files carry
/// the mail-batch mark: the mail bridge sends one mail with all of them.
Future<void> sendAttachmentsThenText({
  required BuildContext context,
  required Room room,
  required List<XFile> files,
  required String text,
  required Future<void> Function() sendText,
  bool allowCaption = true,
  Event? inReplyTo,
  String? threadRootEventId,
  String? threadLastEventId,
  Map<String, Object?>? extraContent,
  bool mailBatch = false,
}) async {
  final scaffoldMessenger = ScaffoldMessenger.of(context);
  final caption = !allowCaption
      ? null
      : mailBatch
      ? mailBatchCaption(text)
      : attachmentCaption(attachmentCount: files.length, text: text);
  final hasText = text.trim().isNotEmpty;
  var textSent = !hasText;
  try {
    await sendAttachments(
      context: context,
      room: room,
      files: files,
      caption: caption,
      inReplyTo: caption != null || !hasText ? inReplyTo : null,
      threadRootEventId: threadRootEventId,
      threadLastEventId: threadLastEventId,
      extraContent: extraContent,
      mailBatchId: mailBatch ? room.client.generateUniqueTransactionId() : null,
    );
    if (caption != null) textSent = true;
  } catch (e, s) {
    Logs().w('Unable to send attachments', e, s);
    if (context.mounted) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text(e.toLocalizedString(context))),
      );
    }
  }
  if (textSent) return;
  try {
    await sendText();
  } catch (e, s) {
    Logs().w('Unable to send text after attachments', e, s);
  }
}

extension SendingSnackBar on ScaffoldMessengerState {
  void showLoadingSnackBar(String title) => showSnackBar(
    SnackBar(
      showCloseIcon: false,
      persist: true,
      content: Row(
        spacing: 8,
        children: [
          Expanded(child: Text(title, overflow: .ellipsis, maxLines: 1)),
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Theme.of(context).colorScheme.onInverseSurface,
            ),
          ),
        ],
      ),
    ),
  );
}
