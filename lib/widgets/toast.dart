import 'package:fluffychat/config/popup_style.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): kurzer Hinweis unten im Fenster, mit Icon und
/// einer Aktion. Aussehen kommt aus dem `snackBarTheme` (siehe
/// `PopupStyle.snackBarTheme`); für neuen Code statt `SnackBar(...)`.
///
/// Mit [error] steht ein Fehler-Symbol in `error` davor. Mit [action] bleibt
/// der Hinweis länger stehen (8 statt 4 Sekunden), aber nie für immer.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showToast(
  BuildContext context,
  String text, {
  IconData? icon,
  SnackBarAction? action,
  bool error = false,
  Duration? duration,
  bool? showCloseIcon,
}) => ScaffoldMessenger.of(context).showToast(
  text,
  icon: icon,
  action: action,
  error: error,
  duration: duration,
  showCloseIcon: showCloseIcon,
);

/// Für Stellen, die den [ScaffoldMessengerState] vor einem `await` holen.
extension ToastMessenger on ScaffoldMessengerState {
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showToast(
    String text, {
    IconData? icon,
    SnackBarAction? action,
    bool error = false,
    Duration? duration,
    bool? showCloseIcon,
  }) => showSnackBar(
    toastSnackBar(
      context,
      text,
      icon: icon,
      action: action,
      error: error,
      duration: duration,
      showCloseIcon: showCloseIcon,
    ),
  );
}

/// Die SnackBar hinter [showToast].
SnackBar toastSnackBar(
  BuildContext context,
  String text, {
  IconData? icon,
  SnackBarAction? action,
  bool error = false,
  Duration? duration,
  bool? showCloseIcon,
}) {
  final style = PopupStyle.of(context);
  final iconData = icon ?? (error ? Icons.error_outline_rounded : null);
  return SnackBar(
    content: Row(
      spacing: 12,
      children: [
        if (iconData != null)
          Icon(
            iconData,
            size: 20,
            color: error ? style.destructiveColor : style.toastIconColor,
          ),
        Expanded(child: Text(text)),
      ],
    ),
    action: action,
    showCloseIcon: showCloseIcon,
    // Seit Flutter 3.32 bleibt eine SnackBar mit Aktion ohne `persist` für
    // immer stehen (auch nach dem Wechsel in einen anderen Chat); ein
    // Hinweis wie „Chat geleert – Rückgängig“ soll nach [duration] gehen.
    persist: false,
    duration:
        duration ??
        (action == null
            ? const Duration(seconds: 4)
            : const Duration(seconds: 8)),
  );
}
