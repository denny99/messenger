// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/popup_style.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): Auswahl von Aktionen im Stil des
/// Nachrichtenmenüs (Karte, Einträge mit Icon und Text, destruktive in
/// `error`). Am Handy fährt sie als Karte von unten herein, am Desktop
/// ([FluffyThemes.isColumnMode]) geht sie als kompaktes Kartenmenü mittig
/// auf. Esc oder ein Tipp daneben ergibt `null`.
Future<T?> showModalActionPopup<T>({
  required BuildContext context,
  required List<AdaptiveModalAction<T>> actions,
  String? title,
  String? message,
  String? cancelLabel,
  bool useRootNavigator = true,
}) {
  final sheet = !FluffyThemes.isColumnMode(context);
  return showAppPopup<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    bottomSheet: sheet,
    builder: (context) => _ActionPopup<T>(
      actions: actions,
      title: title,
      message: message,
      cancelLabel: cancelLabel,
      sheet: sheet,
    ),
  );
}

class _ActionPopup<T> extends StatelessWidget {
  final List<AdaptiveModalAction<T>> actions;
  final String? title;
  final String? message;
  final String? cancelLabel;
  final bool sheet;

  const _ActionPopup({
    required this.actions,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.sheet,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = PopupStyle.of(context);
    final title = this.title;
    final message = this.message;
    final cancelLabel = this.cancelLabel;
    final withIcons = actions.any((action) => action.icon != null);
    final radius = style.menuRadius(context);

    Widget card(Widget child) => Material(
      elevation: style.elevation,
      color: style.cardColor,
      shadowColor: style.shadowColor,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: child,
    );

    final entries = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null || message != null) ...[
          Padding(
            padding: style.entryPaddingTouch,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                if (title != null)
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: style.titleColor,
                    ),
                  ),
                if (message != null)
                  Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: style.textColor,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final action in actions)
                _ActionEntry(
                  label: action.label,
                  icon: withIcons ? (action.icon ?? const SizedBox()) : null,
                  destructive: action.isDestructive,
                  bold: action.isDefaultAction,
                  onTap: () => Navigator.of(context).pop<T>(action.value),
                ),
              // Am Desktop steht Abbrechen als letzter Eintrag in der Karte.
              if (!sheet && cancelLabel != null)
                _ActionEntry(
                  label: cancelLabel,
                  icon: withIcons ? const Icon(Icons.close) : null,
                  onTap: () => Navigator.of(context).pop(null),
                ),
            ],
          ),
        ),
      ],
    );

    if (!sheet) {
      return Center(
        child: Padding(
          padding: style.dialogInset,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: style.menuMaxWidth),
            child: card(SingleChildScrollView(child: entries)),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: style.sheetMaxWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Flexible(child: card(SingleChildScrollView(child: entries))),
              // Am Handy wie gewohnt als eigene Karte darunter.
              if (cancelLabel != null)
                card(
                  InkWell(
                    onTap: () => Navigator.of(context).pop(null),
                    child: Padding(
                      padding: style.entryPaddingTouch,
                      child: Text(
                        cancelLabel,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: style.accentColor,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ein Eintrag wie im Nachrichtenmenü: Icon und Text in einer Zeile.
class _ActionEntry extends StatelessWidget {
  final String label;
  final Widget? icon;
  final bool destructive;
  final bool bold;
  final VoidCallback onTap;

  const _ActionEntry({
    required this.label,
    required this.onTap,
    this.icon,
    this.destructive = false,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = PopupStyle.of(context);
    final icon = this.icon;
    final color = destructive ? style.destructiveColor : style.titleColor;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: style.entryPadding(context),
        child: Row(
          children: [
            if (icon != null) ...[
              IconTheme.merge(
                data: IconThemeData(
                  size: style.entryIconSize,
                  color: destructive ? style.destructiveColor : style.iconColor,
                ),
                child: SizedBox.square(
                  dimension: style.entryIconSize,
                  child: Center(child: icon),
                ),
              ),
              SizedBox(width: style.entryIconGap),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: bold ? FontWeight.w600 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdaptiveModalAction<T> {
  final String label;
  final T value;
  Icon? icon;
  final bool isDefaultAction;
  final bool isDestructive;

  AdaptiveModalAction({
    required this.label,
    required this.value,
    this.icon,
    this.isDefaultAction = false,
    this.isDestructive = false,
  });
}
