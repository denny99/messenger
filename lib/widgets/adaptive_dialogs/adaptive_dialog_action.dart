// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/popup_style.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): Knopf eines Dialogs, auf jeder Plattform im
/// Stil der eigenen Popups. Der Standard-Knopf ([isDefaultAction], sonst
/// [autofocus]) ist ein `FilledButton`, destruktiv in `error`; die anderen
/// sind `TextButton`s. Mit [bigButtons] füllt der Knopf die Breite (die
/// anderen dann als `FilledButton.tonal`), und `AppDialog` stellt solche
/// Knöpfe untereinander.
class AdaptiveDialogAction extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool autofocus;
  final Widget child;
  final bool bigButtons;
  final BorderRadius? borderRadius;

  /// Ohne Wirkung mehr: es gibt keine Cupertino-Knöpfe mehr.
  final TargetPlatform? targetPlatform;

  /// Hervorgehobener Knopf; ohne Angabe der mit [autofocus].
  final bool? isDefaultAction;
  final bool isDestructive;

  static const BorderRadius topRadius = BorderRadius.only(
    topLeft: Radius.circular(AppConfig.borderRadius),
    topRight: Radius.circular(AppConfig.borderRadius),
    bottomLeft: Radius.circular(2),
    bottomRight: Radius.circular(2),
  );
  static const BorderRadius centerRadius = BorderRadius.all(Radius.circular(2));
  static const BorderRadius bottomRadius = BorderRadius.only(
    bottomLeft: Radius.circular(AppConfig.borderRadius),
    bottomRight: Radius.circular(AppConfig.borderRadius),
    topLeft: Radius.circular(2),
    topRight: Radius.circular(2),
  );

  const AdaptiveDialogAction({
    super.key,
    required this.onPressed,
    required this.child,
    this.autofocus = false,
    this.bigButtons = false,
    this.borderRadius,
    this.targetPlatform,
    this.isDefaultAction,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = PopupStyle.of(context);
    final shape = borderRadius == null
        ? null
        : RoundedRectangleBorder(borderRadius: borderRadius!);
    final Widget button;
    if (isDefaultAction ?? autofocus) {
      button = FilledButton(
        style: FilledButton.styleFrom(
          shape: shape,
          backgroundColor: isDestructive ? style.destructiveColor : null,
          foregroundColor: isDestructive ? style.onDestructiveColor : null,
        ),
        onPressed: onPressed,
        autofocus: autofocus,
        child: child,
      );
    } else if (bigButtons) {
      // Untereinander gestapelt: als Fläche, sonst hängt der Text in der Luft.
      button = FilledButton.tonal(
        style: FilledButton.styleFrom(
          shape: shape,
          foregroundColor: isDestructive ? style.destructiveColor : null,
        ),
        onPressed: onPressed,
        autofocus: autofocus,
        child: child,
      );
    } else {
      button = TextButton(
        style: TextButton.styleFrom(
          shape: shape,
          foregroundColor: isDestructive ? style.destructiveColor : null,
        ),
        onPressed: onPressed,
        autofocus: autofocus,
        child: child,
      );
    }
    if (!bigButtons) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

class AdaptiveDialogInkWell extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  const AdaptiveDialogInkWell({
    super.key,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Messenger (Dialog-Stil): überall Material, kein CupertinoButton.
    return Material(
      color: onTap == null
          ? theme.colorScheme.surfaceContainer
          : theme.colorScheme.surfaceBright,
      borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: Center(child: child),
        ),
      ),
    );
  }
}

class AdaptiveIconTextButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  const AdaptiveIconTextButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.secondary;
    return Expanded(
      child: AdaptiveDialogInkWell(
        padding: EdgeInsets.all(8.0),
        onTap: onTap,
        child: Column(
          mainAxisSize: .min,
          children: [
            Icon(icon, color: color),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: color),
              maxLines: 1,
              overflow: .ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
