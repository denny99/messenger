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
    title = count == 1 ? 'Mail löschen?' : '$count Mails löschen?';
    message = count == 1
        ? 'Die Mail wird im Postfach in den Papierkorb verschoben.'
        : 'Die Mails werden im Postfach in den Papierkorb verschoben.';
  } else {
    title = count == 1 ? 'Nachricht löschen?' : '$count Nachrichten löschen?';
    message = 'Sie wird für alle im Chat gelöscht.';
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
