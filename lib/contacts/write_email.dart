import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'email_compose.dart';

/// Messenger: legt über die Mail-Bridge den Chat für eine neue Mail an
/// [address] an und gibt die Raum-ID zurück, null bei Abbruch oder Fehler.
/// Mit mehreren Postfächern das eigene (passend zum Matrix-Konto), sonst
/// fragen. Für die Seite Kontakte und das Kanal-Menü im Personen-Chat.
/// Mit [login] (`email:<Adresse>`) gilt dieses Postfach, ohne Rückfrage
/// (Postfach-Knopf im Mail-Chat).
Future<String?> createEmailChat(
  BuildContext context,
  String address, {
  String? login,
}) async {
  final client = Matrix.of(context).client;
  final chosen = login ?? await _chooseLogin(context, client);
  if (chosen == null || !context.mounted) return null;
  final room = await showFutureLoadingDialog(
    context: context,
    future: () => startEmailChat(client, chosen, address),
  );
  return room.result;
}

/// Das Postfach für eine neue Mail: das einzige oder das zum Matrix-Konto
/// passende, sonst fragen. Null bei Abbruch, Fehler oder ohne Postfach.
Future<String?> _chooseLogin(BuildContext context, Client client) async {
  final logins = await showFutureLoadingDialog(
    context: context,
    future: () => emailLogins(client),
  );
  final list = logins.result;
  if (list == null || !context.mounted) return null;
  if (list.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L10n.of(context).contactsEmailNoMailbox)),
    );
    return null;
  }
  return preferredEmailLogin(list, client.userID!) ??
      await showModalActionPopup<String>(
        context: context,
        title: L10n.of(context).contactsEmailSendFrom,
        cancelLabel: L10n.of(context).cancel,
        actions: [
          for (final l in list)
            AdaptiveModalAction(
              label: l.substring('email:'.length),
              value: l,
              icon: const Icon(Icons.mail_outline),
            ),
        ],
      );
}
