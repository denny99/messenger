import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/motion.dart';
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
    // Messenger (Bewegung): die Flamme geht mit Blenden an und aus.
    return IconButton(
      key: const Key('person_chat_delete_on_read'),
      isSelected: value,
      icon: MotionSwitcher(
        scale: 0.6,
        child: value
            ? Icon(
                Icons.local_fire_department,
                key: const ValueKey(true),
                color: theme.colorScheme.error,
              )
            : const Icon(
                Icons.local_fire_department_outlined,
                key: ValueKey(false),
              ),
      ),
      color: value ? theme.colorScheme.error : null,
      tooltip: value
          ? L10n.of(context).deleteOnReadToggleOn
          : L10n.of(context).deleteOnReadToggle,
      onPressed: () => onChanged(!value),
    );
  }
}

/// Die kleine Flamme am Senden-Knopf, solange die Nachricht nach dem Lesen
/// gelöscht wird. Sieht aus wie ein `Badge` mit Symbol an derselben Stelle,
/// springt aber nicht: sie wächst mit Blenden hervor und geht genauso.
class FlameBadge extends StatelessWidget {
  final bool visible;
  final Widget child;

  const FlameBadge({required this.visible, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        // Wie Badge (oben rechts, um 4 versetzt): 18 × 16 groß.
        Positioned(
          top: -4,
          right: -6,
          child: MotionPop(
            visible: visible,
            child: Badge(
              backgroundColor: theme.colorScheme.error,
              label: Icon(
                Icons.local_fire_department,
                size: 10,
                color: theme.colorScheme.onError,
              ),
            ),
          ),
        ),
      ],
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
