import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Name für Dialoge, die Esc nicht schließen darf (Ladedialog,
/// Schlüssel-Bestätigung): `routeSettings: RouteSettings(name: …)`.
const noEscapeRouteName = 'messenger/no-escape';

/// Fenster ohne eigene Route (die über der Eingabe im Chat), die Esc
/// schließen soll. Wer eins öffnet, meldet die Schließfunktion an und beim
/// Schließen wieder ab; Esc schließt das zuletzt geöffnete.
abstract final class EscapeClosers {
  static final _stack = <VoidCallback>[];

  static void add(VoidCallback close) => _stack
    ..remove(close)
    ..add(close);

  static void remove(VoidCallback close) => _stack.remove(close);

  static bool closeTop() {
    if (_stack.isEmpty) return false;
    _stack.last();
    return true;
  }
}

/// Messenger (Esc): Esc schließt, was oben liegt: einen Dialog, ein Blatt
/// oder ein Menü, sonst ein angemeldetes Fenster ([EscapeClosers]) (Wunsch
/// von Denny, 16.12.2026). Sitzt über allen Navigatoren und greift nur,
/// wenn darunter niemand Esc genommen hat (etwa das Eingabefeld beim
/// Bearbeiten). Material schließt nur Dialoge, die man auch per Tipp
/// daneben schließen kann; die adaptiven auf dem Mac (Cupertino) nie.
class EscapeToClose extends StatelessWidget {
  final GlobalKey<NavigatorState>? rootNavigatorKey;
  final Widget child;

  const EscapeToClose({required this.child, this.rootNavigatorKey, super.key});

  /// Die Route ganz oben: die mit dem Fokus, sonst die oberste des
  /// Wurzel-Navigators.
  static Route<dynamic>? topRoute(NavigatorState? root) {
    final focused = FocusManager.instance.primaryFocus?.context;
    final route = focused == null ? null : ModalRoute.of(focused);
    if (route is PopupRoute && route.isCurrent) return route;
    Route<dynamic>? top;
    root?.popUntil((r) {
      top = r;
      return true;
    });
    return top;
  }

  /// Was Esc schließen würde; true, wenn Esc damit verbraucht ist.
  static bool handleEscape(NavigatorState? root) {
    final route = topRoute(root);
    if (route is PopupRoute) {
      // Ein Ladedialog bleibt, Esc geht auch nicht an das Fenster darunter.
      if (route.settings.name != noEscapeRouteName) {
        route.navigator?.maybePop();
      }
      return true;
    }
    return EscapeClosers.closeTop();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent ||
          event.logicalKey != LogicalKeyboardKey.escape) {
        return KeyEventResult.ignored;
      }
      return handleEscape(rootNavigatorKey?.currentState)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    },
    child: child,
  );
}
