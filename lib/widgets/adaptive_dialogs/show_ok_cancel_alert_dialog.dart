// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:material_ui/material_ui.dart';

enum OkCancelResult { ok, cancel }

/// Messenger (Dialog-Stil): Rückfrage als `AppDialog` auf jeder Plattform.
/// Enter bestätigt (der OK-Knopf hat den Fokus), Esc und ein Tipp daneben
/// brechen ab (Ergebnis `null`).
Future<OkCancelResult?> showOkCancelAlertDialog({
  required BuildContext context,
  required String title,
  String? message,
  String? okLabel,
  String? cancelLabel,
  bool isDestructive = false,
  bool useRootNavigator = true,
}) => showAppDialog<OkCancelResult>(
  context: context,
  useRootNavigator: useRootNavigator,
  builder: (context) => AppDialog(
    title: Text(title),
    content: message == null ? null : AppDialogMessage(message),
    scrollable: true,
    onSubmit: () =>
        Navigator.of(context).pop<OkCancelResult>(OkCancelResult.ok),
    actions: [
      AdaptiveDialogAction(
        key: const Key('ok_cancel_alert_dialog_cancel_button'),
        onPressed: () =>
            Navigator.of(context).pop<OkCancelResult>(OkCancelResult.cancel),
        child: Text(cancelLabel ?? L10n.of(context).cancel),
      ),
      AdaptiveDialogAction(
        key: const Key('ok_cancel_alert_dialog_ok_button'),
        onPressed: () =>
            Navigator.of(context).pop<OkCancelResult>(OkCancelResult.ok),
        autofocus: true,
        isDestructive: isDestructive,
        child: Text(okLabel ?? L10n.of(context).ok),
      ),
    ],
  ),
);

Future<OkCancelResult?> showOkAlertDialog({
  required BuildContext context,
  required String title,
  String? message,
  String? okLabel,
  bool useRootNavigator = true,
}) => showAppDialog<OkCancelResult>(
  context: context,
  useRootNavigator: useRootNavigator,
  builder: (context) => AppDialog(
    title: Text(title),
    content: message == null ? null : AppDialogMessage(message),
    scrollable: true,
    onSubmit: () =>
        Navigator.of(context).pop<OkCancelResult>(OkCancelResult.ok),
    actions: [
      AdaptiveDialogAction(
        key: const Key('ok_alert_dialog_ok_button'),
        onPressed: () =>
            Navigator.of(context).pop<OkCancelResult>(OkCancelResult.ok),
        autofocus: true,
        child: Text(okLabel ?? L10n.of(context).close),
      ),
    ],
  ),
);
