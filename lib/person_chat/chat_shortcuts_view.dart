import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_shortcuts.dart';

/// Messenger (Kürzel): ein Kürzel rechts in einem Menüeintrag, gedämpft wie
/// in den Menüs des Macs.
class ShortcutLabel extends StatelessWidget {
  final String label;

  const ShortcutLabel(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 24),
      child: Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Eine Gruppe der Übersicht: Überschrift und Kürzel mit Bedeutung.
typedef ShortcutSection = ({String title, List<(ShortcutHint, String)> rows});

/// Alle Kürzel des Personen-Chats für die Übersicht, in der Reihenfolge, in
/// der man sie braucht. [sendOnEnter]: ↩ sendet (Einstellung).
List<ShortcutSection> chatShortcutSections(
  L10n l10n, {
  required bool sendOnEnter,
}) {
  ShortcutHint hint(ChatShortcut s) => chatShortcutHints[s]!;
  return [
    (
      title: l10n.chatShortcutSectionWriting,
      rows: [
        if (sendOnEnter) ...[
          (const ShortcutHint('↩', primary: false), l10n.send),
          (
            const ShortcutHint('↩', primary: false, shift: true),
            l10n.chatShortcutNewLine,
          ),
        ],
        (const ShortcutHint('B'), l10n.chatShortcutBold),
        (const ShortcutHint('I'), l10n.chatShortcutItalic),
        (const ShortcutHint('E'), l10n.chatShortcutEmojiPanel),
        (const ShortcutHint('↑', primary: false), l10n.chatShortcutEditLast),
        (hint(ChatShortcut.replyOlder), l10n.chatShortcutReplyOlder),
        (hint(ChatShortcut.replyNewer), l10n.chatShortcutReplyNewer),
        (const ShortcutHint('esc', primary: false), l10n.chatShortcutEndMode),
      ],
    ),
    (
      title: l10n.chatShortcutSectionHovered,
      rows: [
        (hint(ChatShortcut.replyToHovered), l10n.reply),
        (hint(ChatShortcut.copyHovered), l10n.copy),
        (hint(ChatShortcut.forwardHovered), l10n.forward),
        (hint(ChatShortcut.deleteHovered), l10n.delete),
      ],
    ),
    (
      title: l10n.chatShortcutSectionSelected,
      rows: [
        (const ShortcutHint('C'), l10n.copy),
        (const ShortcutHint('F', shift: true), l10n.forward),
        (const ShortcutHint('⌫', primary: false), l10n.delete),
      ],
    ),
    (
      title: l10n.chatShortcutSectionOpenChat,
      rows: [
        (hint(ChatShortcut.toggleRead), l10n.chatShortcutToggleRead),
        (hint(ChatShortcut.archive), l10n.chatShortcutToggleArchive),
        (hint(ChatShortcut.mute), l10n.chatShortcutToggleMute),
        (hint(ChatShortcut.deleteChat), l10n.chatShortcutDeleteChatEmptyInput),
        (const ShortcutHint('⌫', shift: true), l10n.personChatDelete),
      ],
    ),
  ];
}

/// Messenger (Kürzel): die Übersicht aller Tastenkürzel des Chats.
Future<void> showChatShortcutsDialog(BuildContext context) => showAppDialog(
  context: context,
  builder: (context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final sections = chatShortcutSections(
      l10n,
      sendOnEnter: AppSettings.sendOnEnter.value,
    );
    return AppDialog(
      title: Text(l10n.chatShortcutsTitle),
      maxWidth: 420,
      scrollable: true,
      onSubmit: () => Navigator.of(context).pop(),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final section in sections) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                section.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final (hint, meaning) in section.rows)
              if (hint.label(l10n) case final label?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text(meaning)),
                      ShortcutLabel(label),
                    ],
                  ),
                ),
          ],
        ],
      ),
      actions: [
        AdaptiveDialogAction(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  },
);
