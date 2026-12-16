import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';

/// Fragt vor dem Löschen von [count] Nachrichten in [room] nach, ohne Feld
/// für einen Grund (das las ohnehin niemand). In Mail-Räumen sagt der Text,
/// was die Bridge tut: die Mail wandert im Postfach in den Papierkorb.
Future<bool> confirmDeleteMessages(
  BuildContext context,
  Room room, {
  int count = 1,
}) async {
  final l10n = L10n.of(context);
  final mail = isEmailConversation(room);
  final String title;
  final String message;
  if (mail) {
    title = l10n.mailDeleteTitle(count);
    message = l10n.mailDeleteMessage(count);
  } else {
    title = l10n.messageDeleteTitle(count);
    message = l10n.messageDeleteForEveryone;
  }
  final result = await showOkCancelAlertDialog(
    context: context,
    title: title,
    message: message,
    okLabel: l10n.delete,
    cancelLabel: l10n.cancel,
    isDestructive: true,
  );
  return result == OkCancelResult.ok;
}
