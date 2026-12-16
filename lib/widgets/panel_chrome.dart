import 'package:material_ui/material_ui.dart';

/// Messenger (Eingabe): gemeinsame Teile der Fenster über der Eingabe
/// (Emojis, Sticker), damit Suche und Leiste überall gleich aussehen.

/// Suchfeld oben im Fenster: Pille mit Lupe, „Suchen“ und einem X zum
/// Leeren, sobald etwas drinsteht.
class PanelSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;

  const PanelSearchField({
    required this.controller,
    this.hintText = 'Suchen',
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        decoration: InputDecoration(
          filled: true,
          fillColor: theme.colorScheme.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderSide: BorderSide.none,
            borderRadius: BorderRadius.circular(99),
          ),
          contentPadding: EdgeInsets.zero,
          hintText: hintText,
          prefixIcon: const Icon(Icons.search_outlined),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Suche leeren',
                  onPressed: controller.clear,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected
              ? theme.colorScheme.surfaceContainerHighest
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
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
