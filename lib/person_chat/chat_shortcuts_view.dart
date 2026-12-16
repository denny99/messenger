import 'package:fluffychat/config/setting_keys.dart';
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
List<ShortcutSection> chatShortcutSections({required bool sendOnEnter}) {
  ShortcutHint hint(ChatShortcut s) => chatShortcutHints[s]!;
  return [
    (
      title: 'Schreiben',
      rows: [
        if (sendOnEnter) ...[
          (const ShortcutHint('↩', primary: false), 'Senden'),
          (const ShortcutHint('↩', primary: false, shift: true), 'Neue Zeile'),
        ],
        (const ShortcutHint('B'), 'Fett'),
        (const ShortcutHint('I'), 'Kursiv'),
        (const ShortcutHint('E'), 'Emoji, Sticker und GIFs'),
        (
          const ShortcutHint('↑', primary: false),
          'Letzte eigene Nachricht bearbeiten',
        ),
        (hint(ChatShortcut.replyOlder), 'Auf die vorige Nachricht antworten'),
        (hint(ChatShortcut.replyNewer), 'Auf die nächste Nachricht antworten'),
        (
          const ShortcutHint('esc', primary: false),
          'Antwort, Bearbeiten oder Auswahl beenden',
        ),
      ],
    ),
    (
      title: 'Nachricht unter dem Mauszeiger',
      rows: [
        (hint(ChatShortcut.replyToHovered), 'Antworten'),
        (hint(ChatShortcut.copyHovered), 'Kopieren'),
        (hint(ChatShortcut.forwardHovered), 'Weiterleiten'),
        (hint(ChatShortcut.deleteHovered), 'Löschen'),
      ],
    ),
    (
      title: 'Ausgewählte Nachrichten',
      rows: [
        (const ShortcutHint('C'), 'Kopieren'),
        (const ShortcutHint('F', shift: true), 'Weiterleiten'),
        (const ShortcutHint('⌫', primary: false), 'Löschen'),
      ],
    ),
    (
      title: 'Offener Chat',
      rows: [
        (hint(ChatShortcut.toggleRead), 'Gelesen / ungelesen'),
        (hint(ChatShortcut.archive), 'Archivieren / zurückholen'),
        (hint(ChatShortcut.mute), 'Stumm / wieder laut'),
        (
          hint(ChatShortcut.deleteChat),
          'Chat löschen (bei leerem Eingabefeld)',
        ),
        (const ShortcutHint('⌫', shift: true), 'Chat löschen'),
      ],
    ),
  ];
}

/// Messenger (Kürzel): die Übersicht aller Tastenkürzel des Chats.
Future<void> showChatShortcutsDialog(BuildContext context) => showDialog(
  context: context,
  builder: (context) {
    final theme = Theme.of(context);
    final sections = chatShortcutSections(
      sendOnEnter: AppSettings.sendOnEnter.value,
    );
    return AlertDialog(
      title: const Text('Tastenkürzel'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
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
                  if (hint.label() case final label?)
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
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Schließen'),
        ),
      ],
    );
  },
);
