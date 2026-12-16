import 'dart:ui' as ui;

import 'package:fluffychat/config/popup_style.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/utils/url_launcher.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:flutter/services.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): zeigt [builder] als Dialog im Stil der eigenen
/// Popups, auf jeder Plattform gleich (kein Cupertino). Am Touchscreen liegt
/// dahinter der abgedunkelte, unscharfe Hintergrund wie beim
/// Nachrichtenmenü, am Zeiger nur ein leichter Schleier. Maße und Farben aus
/// [PopupStyle].
///
/// Esc schließt den Dialog über `EscapeToClose`; einer, der nicht weg darf,
/// bekommt `RouteSettings(name: noEscapeRouteName)`.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
}) => showAppPopup<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
);

/// Wie [showAppDialog]; mit [bottomSheet] fährt der Inhalt von unten herein
/// (Aktions-Popup am Handy) statt mittig aufzugehen.
Future<T?> showAppPopup<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  bool bottomSheet = false,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  // Wie showDialog: Theme und Übersetzungen des Aufrufers mitnehmen.
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final style = PopupStyle.of(context);
  final touch = PopupStyle.isTouch(context);
  return navigator.push<T>(
    RawDialogRoute<T>(
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: touch ? style.barrierColorTouch : style.barrierColorPointer,
      transitionDuration: style.transitionDuration,
      settings: routeSettings,
      transitionBuilder: (_, _, _, child) => child,
      pageBuilder: (context, animation, _) {
        final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        Widget child = Builder(builder: builder);
        child = bottomSheet
            ? SlideTransition(
                position: curved.drive(
                  Tween(begin: const Offset(0, 0.15), end: Offset.zero),
                ),
                child: child,
              )
            : ScaleTransition(
                scale: curved.drive(Tween(begin: 0.96, end: 1.0)),
                child: child,
              );
        return themes.wrap(
          Stack(
            children: [
              if (touch && style.barrierBlur > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: _BlurBackdrop(
                      animation: curved,
                      sigma: style.barrierBlur,
                    ),
                  ),
                ),
              Positioned.fill(
                child: SafeArea(
                  child: FadeTransition(opacity: curved, child: child),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _BlurBackdrop extends StatelessWidget {
  final Animation<double> animation;
  final double sigma;

  const _BlurBackdrop({required this.animation, required this.sigma});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final s = sigma * animation.value;
      return BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: s, sigmaY: s),
        child: const SizedBox.expand(),
      );
    },
  );
}

/// Messenger (Dialog-Stil): die Dialog-Karte, die alle Dialoge der App
/// zeichnen. Aufbau wie `AlertDialog` (Titel, Inhalt, Knöpfe unten rechts),
/// aber mittig, höchstens [PopupStyle.dialogMaxWidth] breit, in
/// `surfaceContainer` mit Schatten. Am Handy stehen zwei Knöpfe gleich breit
/// nebeneinander; lauter `AdaptiveDialogAction(bigButtons: true)` stehen
/// untereinander.
///
/// [onSubmit] läuft bei Enter, sofern nicht ein Knopf oder ein mehrzeiliges
/// Eingabefeld den Fokus hat. Ein Knopf mit `autofocus` löst Enter selbst
/// aus.
class AppDialog extends StatelessWidget {
  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final VoidCallback? onSubmit;

  /// Inhalt in einer Scroll-Ansicht (für langen Text). Inhalte, die selbst
  /// scrollen, lassen das aus.
  final bool scrollable;
  final double? maxWidth;
  final EdgeInsetsGeometry? padding;

  const AppDialog({
    super.key,
    this.icon,
    this.title,
    this.content,
    this.actions,
    this.onSubmit,
    this.scrollable = false,
    this.maxWidth,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = PopupStyle.of(context);
    final icon = this.icon;
    final title = this.title;
    final actions = this.actions ?? const <Widget>[];
    var body = content;
    if (body != null) {
      body = DefaultTextStyle.merge(
        style: theme.textTheme.bodyMedium?.copyWith(color: style.textColor),
        child: body,
      );
      if (scrollable) body = SingleChildScrollView(child: body);
      body = Flexible(child: body);
    }

    return _SubmitOnEnter(
      onSubmit: onSubmit,
      child: Dialog(
        backgroundColor: style.cardColor,
        surfaceTintColor: style.cardColor,
        elevation: style.elevation,
        shadowColor: style.shadowColor,
        insetPadding: style.dialogInset,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.dialogRadius),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth ?? style.dialogMaxWidth,
          ),
          child: Padding(
            padding: padding ?? style.dialogPadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (icon != null)
                  Padding(
                    padding: EdgeInsets.only(bottom: style.titleGap),
                    child: IconTheme.merge(
                      data: IconThemeData(size: 40, color: style.accentColor),
                      child: Center(child: icon),
                    ),
                  ),
                if (title != null)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: body == null ? 0 : style.titleGap,
                    ),
                    child: DefaultTextStyle.merge(
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: style.titleColor,
                      ),
                      child: title,
                    ),
                  ),
                ?body,
                if (actions.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(
                      top: body == null && title == null ? 0 : style.actionsGap,
                    ),
                    child: _DialogActions(actions: actions),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogActions extends StatelessWidget {
  final List<Widget> actions;

  const _DialogActions({required this.actions});

  @override
  Widget build(BuildContext context) {
    final spacing = PopupStyle.of(context).actionSpacing;
    final stacked = actions.every(
      (action) => action is AdaptiveDialogAction && action.bigButtons,
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: spacing / 2,
        children: actions,
      );
    }
    // Am Handy zwei Knöpfe gleich breit nebeneinander.
    if (actions.length == 2 && !FluffyThemes.isColumnMode(context)) {
      return Row(
        spacing: spacing,
        children: [for (final action in actions) Expanded(child: action)],
      );
    }
    return OverflowBar(
      alignment: MainAxisAlignment.end,
      spacing: spacing,
      overflowSpacing: spacing / 2,
      overflowAlignment: OverflowBarAlignment.end,
      children: actions,
    );
  }
}

/// Enter löst [onSubmit] aus, außer ein Knopf hat den Fokus (der löst sich
/// selbst aus) oder ein mehrzeiliges Eingabefeld (dort ist Enter ein
/// Zeilenumbruch).
class _SubmitOnEnter extends StatelessWidget {
  final VoidCallback? onSubmit;
  final Widget child;

  const _SubmitOnEnter({required this.onSubmit, required this.child});

  @override
  Widget build(BuildContext context) {
    final onSubmit = this.onSubmit;
    if (onSubmit == null) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter) {
          return KeyEventResult.ignored;
        }
        final focused = FocusManager.instance.primaryFocus?.context;
        if (focused != null) {
          if (focused.findAncestorWidgetOfExactType<InkWell>() != null) {
            return KeyEventResult.ignored;
          }
          final editable = focused
              .findAncestorWidgetOfExactType<EditableText>();
          if (editable != null &&
              !editable.readOnly &&
              editable.maxLines != 1) {
            return KeyEventResult.ignored;
          }
        }
        onSubmit();
        return KeyEventResult.handled;
      },
      child: child,
    );
  }
}

/// Text eines Dialogs: markierbar, Links anklickbar.
class AppDialogMessage extends StatelessWidget {
  final String text;

  const AppDialogMessage(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = PopupStyle.of(context);
    return SelectableLinkify(
      text: text,
      textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
      style: theme.textTheme.bodyMedium?.copyWith(color: style.textColor),
      linkStyle: TextStyle(
        color: style.accentColor,
        decorationColor: style.accentColor,
      ),
      options: const LinkifyOptions(humanize: false),
      onOpen: (url) => UrlLauncher(context, url.url).launchUrl(),
    );
  }
}
