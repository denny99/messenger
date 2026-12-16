import 'package:fluffychat/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'delete_on_read.dart';

/// Schalter im Eingabefeld: ist er an, wird die nächste Nachricht (Text und
/// Anhänge) gelöscht, sobald das Gegenüber sie gelesen hat.
class DeleteOnReadToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const DeleteOnReadToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IconButton(
      key: const Key('person_chat_delete_on_read'),
      isSelected: value,
      icon: const Icon(Icons.local_fire_department_outlined),
      selectedIcon: const Icon(Icons.local_fire_department),
      color: value ? theme.colorScheme.error : null,
      tooltip: value
          ? L10n.of(context).deleteOnReadToggleOn
          : L10n.of(context).deleteOnReadToggle,
      onPressed: () => onChanged(!value),
    );
  }
}

/// Die Flamme an einer eigenen „Nach dem Lesen löschen“-Nachricht, bis sie
/// gelöscht ist (eine Redaction leert den Inhalt, dann fehlt die Markierung).
class DeleteOnReadMark extends StatelessWidget {
  final Color? color;

  const DeleteOnReadMark({super.key, this.color});

  /// Ob [event] die Flamme bekommt.
  static bool shows(Event event) =>
      !event.redacted && isDeleteOnReadContent(event.content);

  @override
  Widget build(BuildContext context) {
    final label = L10n.of(context).deleteOnReadMark;
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: Tooltip(
        message: label,
        child: Icon(
          Icons.local_fire_department,
          size: 14,
          color: color ?? Theme.of(context).colorScheme.error,
          semanticLabel: label,
        ),
      ),
    );
  }
}
