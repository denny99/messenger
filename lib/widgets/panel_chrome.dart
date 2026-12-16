import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Eingabe): gemeinsame Teile der Fenster über der Eingabe
/// (Emojis, Sticker), damit Suche und Leiste überall gleich aussehen.

/// Suchfeld oben im Fenster: Pille mit Lupe, „Suchen“ und einem X zum
/// Leeren, sobald etwas drinsteht.
class PanelSearchField extends StatelessWidget {
  final TextEditingController controller;

  /// Ohne: „Suchen“ ([L10n.search]).
  final String? hintText;
  final FocusNode? focusNode;

  const PanelSearchField({
    required this.controller,
    this.hintText,
    this.focusNode,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        focusNode: focusNode,
        decoration: InputDecoration(
          filled: true,
          fillColor: theme.colorScheme.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(99),
          ),
          contentPadding: EdgeInsets.zero,
          hintText: hintText ?? L10n.of(context).search,
          prefixIcon: const Icon(Icons.search_outlined),
          // Messenger: Leeren-Knopf ploppt auf, sobald etwas dasteht.
          suffixIcon: MotionPop(
            visible: value.text.isNotEmpty,
            child: IconButton(
              icon: const Icon(Icons.close),
              tooltip: L10n.of(context).panelClearSearch,
              onPressed: controller.clear,
            ),
          ),
        ),
      ),
    );
  }
}

/// Leiste unten im Fenster mit einem Knopf je Abschnitt.
class PanelBar extends StatelessWidget {
  final Widget child;

  const PanelBar({required this.child, super.key});

  static const height = 52.0;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: child,
  );
}

/// Ein Knopf der [PanelBar]: der gewählte Abschnitt liegt auf einer hellen
/// Fläche mit runden Ecken.
class PanelBarButton extends StatelessWidget {
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  /// Feste Breite; ohne füllt der Knopf, was er bekommt.
  final double? width;

  const PanelBarButton({
    required this.selected,
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.width = 44,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mark = theme.colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Tooltip(
        message: tooltip,
        // Messenger (Bewegung): die Markierung des gewählten Tabs blendet
        // über.
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: selected ? mark : mark.withAlpha(0)),
          duration: Motion.of(context, Motion.fast),
          curve: Motion.curve,
          builder: (context, color, child) => Material(
            color: color,
            borderRadius: BorderRadius.circular(10),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: width,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Messenger (Eingabe): ein Schritt mit den Pfeiltasten in einem Raster.
/// [rows] sind die Reihen, je Feld, ob die Tastatur es ansteuert. [from]
/// ist die markierte Stelle (Reihe, Spalte), null: noch keine; dann
/// landen ↓ und → auf dem ersten Feld. ←/→ ([dx]) gehen in Lesefolge
/// über Reihen hinweg, ↑/↓ ([dy]) in die nächste Reihe mit einem Feld, so
/// nah an der Spalte wie möglich. null zurück: ↑ über die erste Reihe
/// hinaus, die Markierung geht zurück ins Suchfeld.
(int, int)? stepGridCursor(
  List<List<bool>> rows,
  (int, int)? from, {
  int dx = 0,
  int dy = 0,
}) {
  final cells = [
    for (final (r, row) in rows.indexed)
      for (final (c, selectable) in row.indexed)
        if (selectable) (r, c),
  ];
  if (cells.isEmpty) return null;
  if (from == null || !cells.contains(from)) {
    return dx > 0 || dy > 0 ? cells.first : null;
  }
  if (dx != 0) {
    final i = (cells.indexOf(from) + dx).clamp(0, cells.length - 1);
    return cells[i];
  }
  if (dy == 0) return from;
  final (row, column) = from;
  for (var r = row + dy; r >= 0 && r < rows.length; r += dy) {
    int? best;
    for (final (c, selectable) in rows[r].indexed) {
      if (selectable &&
          (best == null || (c - column).abs() < (best - column).abs())) {
        best = c;
      }
    }
    if (best != null) return (r, best);
  }
  return dy < 0 ? null : from;
}
