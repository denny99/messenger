import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/trust_user_key_dialog.dart';
import 'package:fluffychat/pages/chat/utils/web_file_to_x_file.dart';
import 'package:fluffychat/utils/localized_exception_extension.dart';
import 'package:fluffychat/utils/ogg_opus_remuxer.dart';
import 'package:fluffychat/utils/other_party_can_receive.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';
import 'package:universal_html/universal_html.dart' as web;

import 'composer_logic.dart';
import 'giphy.dart';

/// Was das Eingabefeld des Personen-Chats in einen Raum schickt, aus dem
/// früheren Einzelchat (lib/pages/chat/chat.dart) übernommen und auf einen
/// [Room] statt den ChatController umgestellt: gesendet wird in den gewählten
/// Kanal.

/// Warum in [room] gerade nichts geschrieben werden kann, sonst `null`: keine
/// Berechtigung (wie im Einzelchat, der das Feld dann ausblendet; Einladungen
/// zählen nicht) oder die Gegenseite hat in einem verschlüsselten Raum kein
/// Gerät, das empfangen kann.
String? composerBlockedReason(BuildContext context, Room room) {
  if (room.membership != Membership.invite && !room.canSendDefaultMessages) {
    return 'Du darfst in diesem Chat nicht schreiben.';
  }
  if (!room.otherPartyCanReceiveMessages) {
    return L10n.of(context).otherPartyNotLoggedIn;
  }
  return null;
}

/// Fragt wie der Einzelchat nach, wenn [text] mit einem unbekannten
/// `/befehl` beginnt. Ergebnis ist `parseCommands` für
/// [Room.sendTextEvent]; `null` heißt abbrechen.
Future<bool?> confirmUnknownCommand(
  BuildContext context,
  Room room,
  String text,
) async {
  final command = unknownCommand(text, room.client.commands.keys);
  if (command == null) return true;
  final l10n = L10n.of(context);
  final result = await showOkCancelAlertDialog(
    context: context,
    title: l10n.commandInvalid,
    message: l10n.commandMissing(command),
    okLabel: l10n.sendAsText,
    cancelLabel: l10n.cancel,
  );
  return result == OkCancelResult.ok ? false : null;
}

/// Schickt eine Aufnahme aus [RecordingViewModelState.stopAndSend] als
/// Sprachnachricht (`m.audio` mit `org.matrix.msc3245.voice`) in [room].
/// Gibt `true` zurück, wenn sie raus ist.
Future<bool> sendVoiceMessage(
  BuildContext context,
  Room room, {
  required String path,
  required int duration,
  required List<int> waveform,
  required String fileName,
  Event? inReplyTo,
}) async {
  final proceed = await showTrustUserInRoomDialog(context, room);
  if (!context.mounted || !proceed) return false;
  final scaffoldMessenger = ScaffoldMessenger.of(context);

  final bytesResult = await showFutureLoadingDialog(
    context: context,
    future: () => XFile(path).readAsBytes(),
  );
  var bytes = bytesResult.result;
  if (bytes == null) return false;

  // Androids MediaMuxer schreibt kaputte Ogg-Container.
  if (PlatformInfos.isAndroid && fileName.endsWith('.ogg')) {
    bytes = remuxOggOpus(bytes);
  }

  final mimeType = lookupMimeType(fileName, headerBytes: bytes);
  final extension = mimeType == null ? null : extensionFromMime(mimeType);
  final file = MatrixAudioFile(
    bytes: bytes,
    name: voiceMessageFileName(fileName, extension),
    mimeType: mimeType,
  );

  try {
    await room.sendFileEvent(
      file,
      inReplyTo: inReplyTo,
      extraContent: voiceMessageExtraContent(
        fileInfo: file.info,
        duration: duration,
        waveform: waveform,
      ),
    );
  } catch (e) {
    if (context.mounted) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text(e.toLocalizedString(context))),
      );
    }
    return false;
  }
  return true;
}

/// Schickt einen Sticker aus dem [StickerPickerDialog] in [room]. `false`,
/// wenn der Nutzer beim Vertrauens-Dialog abbricht.
Future<bool> sendSticker(
  BuildContext context,
  Room room,
  ImagePackImageContent sticker,
) async {
  final proceed = await showTrustUserInRoomDialog(context, room);
  if (!proceed) return false;
  await room.sendEvent({
    'body': sticker.body,
    'info': sticker.info ?? {},
    'url': sticker.url.toString(),
  }, type: EventTypes.Sticker);
  return true;
}

/// Messenger (GIFs): lädt das Original von [gif] und schickt es als Bild
/// (`image/gif` mit Breite und Höhe) in [room], wie Bilder aus dem
/// Eingabefeld über `room.sendFileEvent`, aber ohne Verkleinern (das machte
/// aus dem GIF ein Standbild). `false`, wenn der Nutzer abbricht.
Future<bool> sendGif(
  BuildContext context,
  Room room,
  GiphyGif gif,
  GiphyClient giphy,
) async {
  final proceed = await showTrustUserInRoomDialog(context, room);
  if (!proceed) return false;
  final bytes = await giphy.download(gif);
  await room.sendFileEvent(
    MatrixImageFile(
      bytes: bytes,
      name: '${gif.title.isEmpty ? 'GIF' : gif.title}.gif',
      mimeType: 'image/gif',
      width: gif.width,
      height: gif.height,
    ),
  );
  return true;
}

/// Im Web: Dateien, die in die Seite eingefügt werden, gehen an [onFiles]
/// (wie `_handleClipboardFilePasteWeb` im Einzelchat). Gibt die Funktion
/// zurück, die das Lauschen beendet; außerhalb des Webs tut beides nichts.
VoidCallback listenWebFilePaste(
  BuildContext Function() context,
  void Function(List<XFile> files) onFiles,
) {
  Future<void> onPaste(web.Event event) async {
    if (event is! web.ClipboardEvent) return;
    final clipboardFiles = event.clipboardData?.files;
    if (clipboardFiles == null || clipboardFiles.isEmpty) return;
    // Der Browser leert clipboardData beim ersten await: erst kopieren.
    final files = clipboardFiles.toList();
    event.preventDefault();
    event.stopPropagation();
    final result = await showFutureLoadingDialog(
      context: context(),
      future: () async {
        final xFiles = <XFile>[];
        for (final file in files) {
          xFiles.add(await webToXFile(file));
        }
        return xFiles;
      },
    );
    final xFiles = result.result;
    if (xFiles != null && xFiles.isNotEmpty) onFiles(xFiles);
  }

  web.window.addEventListener('paste', onPaste);
  return () => web.window.removeEventListener('paste', onPaste);
}
