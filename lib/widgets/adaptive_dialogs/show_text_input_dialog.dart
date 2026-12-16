// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/dialog_text_field.dart';
import 'package:material_ui/material_ui.dart';

Future<String?> showTextInputDialog({
  required BuildContext context,
  required String title,
  String? message,
  String? okLabel,
  String? cancelLabel,
  bool useRootNavigator = true,
  String? hintText,
  String? labelText,
  String? initialText,
  String? prefixText,
  String? suffixText,
  bool obscureText = false,
  bool isDestructive = false,
  int? minLines,
  int? maxLines,
  String? Function(String input)? validator,
  TextInputType? keyboardType,
  int? maxLength,
  bool autocorrect = true,
}) {
  // TODO: Dispose this somewhere
  final controller = TextEditingController(text: initialText);
  // Messenger (Dialog-Stil): ohne Angabe einzeilig, damit Enter bestätigt.
  final lines = maxLines ?? (minLines == null ? 1 : null);
  return showAppDialog<String>(
    context: context,
    useRootNavigator: useRootNavigator,
    builder: (context) {
      final error = ValueNotifier<String?>(null);
      void submit() {
        final input = controller.text;
        final errorText = validator?.call(input);
        if (errorText != null) {
          error.value = errorText;
          return;
        }
        Navigator.of(context).pop<String>(input);
      }

      return AppDialog(
        title: Text(title),
        onSubmit: submit,
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            if (message != null) ...[
              Flexible(
                child: SingleChildScrollView(child: AppDialogMessage(message)),
              ),
              const SizedBox(height: 16),
            ],
            ValueListenableBuilder<String?>(
              valueListenable: error,
              builder: (context, error, _) {
                return DialogTextField(
                  hintText: hintText,
                  errorText: error,
                  labelText: labelText,
                  controller: controller,
                  initialText: initialText,
                  prefixText: prefixText,
                  suffixText: suffixText,
                  minLines: minLines,
                  maxLines: lines,
                  maxLength: maxLength,
                  keyboardType: keyboardType,
                  obscureText: obscureText,
                  autofocus: true,
                  onSubmitted: lines == 1 ? (_) => submit() : null,
                );
              },
            ),
          ],
        ),
        actions: [
          AdaptiveDialogAction(
            onPressed: () => Navigator.of(context).pop(null),
            child: Text(cancelLabel ?? L10n.of(context).cancel),
          ),
          AdaptiveDialogAction(
            onPressed: submit,
            isDefaultAction: true,
            isDestructive: isDestructive,
            child: Text(okLabel ?? L10n.of(context).ok),
          ),
        ],
      );
    },
  );
}
