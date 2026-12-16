import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

/// Messenger (Dialog-Stil): Farben, Radien, Schatten und Abstände aller
/// Dialoge, Aktions-Popups, Ladedialoge und Toasts an einer Stelle. Vorbild
/// ist das Nachrichtenmenü (`lib/person_chat/message_context_menu.dart`):
/// Karte in `surfaceContainer` mit Schatten, am Touchscreen dahinter
/// abgedunkelt und unscharf. Alle Farben kommen aus dem [ColorScheme], also
/// passen hell und dunkel von selbst.
///
/// `FluffyThemes.buildTheme` registriert den Stil; die Widgets lesen ihn mit
/// [PopupStyle.of] und tragen selbst keine Farben oder Maße.
@immutable
class PopupStyle extends ThemeExtension<PopupStyle> {
  /// Fläche der Karten (Dialog, Menü, Blatt).
  final Color cardColor;
  final Color shadowColor;
  final double elevation;

  /// Radius der Dialog-Karte.
  final double dialogRadius;

  /// Radius der Menü-Karten, am Touchscreen und am Zeiger (wie das
  /// Nachrichtenmenü).
  final double menuRadiusTouch;
  final double menuRadiusPointer;

  final double dialogMaxWidth;
  final double loadingMaxWidth;
  final double menuMaxWidth;
  final double sheetMaxWidth;

  /// Innenabstand der Dialog-Karte und Abstand zum Fensterrand.
  final EdgeInsets dialogPadding;
  final EdgeInsets dialogInset;

  /// Abstand zwischen Titel, Text und Knöpfen im Dialog.
  final double titleGap;
  final double actionsGap;
  final double actionSpacing;

  /// Einträge in Menüs (Icon und Text).
  final EdgeInsets entryPaddingTouch;
  final EdgeInsets entryPaddingPointer;
  final double entryIconSize;
  final double entryIconGap;

  /// Hintergrund hinter Dialogen: am Touchscreen dunkler und unscharf, am
  /// Zeiger nur ein leichter Schleier.
  final Color barrierColorTouch;
  final Color barrierColorPointer;
  final double barrierBlur;
  final Duration transitionDuration;

  final Color titleColor;
  final Color textColor;
  final Color iconColor;
  final Color accentColor;
  final Color destructiveColor;
  final Color onDestructiveColor;

  /// Toasts (SnackBars).
  final Color toastColor;
  final Color onToastColor;
  final Color toastIconColor;
  final Color toastActionColor;
  final double toastRadius;
  final double toastElevation;
  final EdgeInsets toastInset;

  const PopupStyle({
    required this.cardColor,
    required this.shadowColor,
    required this.elevation,
    required this.dialogRadius,
    required this.menuRadiusTouch,
    required this.menuRadiusPointer,
    required this.dialogMaxWidth,
    required this.loadingMaxWidth,
    required this.menuMaxWidth,
    required this.sheetMaxWidth,
    required this.dialogPadding,
    required this.dialogInset,
    required this.titleGap,
    required this.actionsGap,
    required this.actionSpacing,
    required this.entryPaddingTouch,
    required this.entryPaddingPointer,
    required this.entryIconSize,
    required this.entryIconGap,
    required this.barrierColorTouch,
    required this.barrierColorPointer,
    required this.barrierBlur,
    required this.transitionDuration,
    required this.titleColor,
    required this.textColor,
    required this.iconColor,
    required this.accentColor,
    required this.destructiveColor,
    required this.onDestructiveColor,
    required this.toastColor,
    required this.onToastColor,
    required this.toastIconColor,
    required this.toastActionColor,
    required this.toastRadius,
    required this.toastElevation,
    required this.toastInset,
  });

  /// Der Stil zum Farbschema der App.
  factory PopupStyle.fromScheme(ColorScheme scheme) => PopupStyle(
    cardColor: scheme.surfaceContainer,
    // Wie `Colors.black54` beim Nachrichtenmenü.
    shadowColor: scheme.shadow.withAlpha(138),
    elevation: 8,
    dialogRadius: 20,
    menuRadiusTouch: 16,
    menuRadiusPointer: 10,
    dialogMaxWidth: 360,
    loadingMaxWidth: 300,
    menuMaxWidth: 320,
    sheetMaxWidth: 512,
    dialogPadding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
    dialogInset: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    titleGap: 10,
    actionsGap: 20,
    actionSpacing: 8,
    entryPaddingTouch: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    entryPaddingPointer: const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 8,
    ),
    entryIconSize: 20,
    entryIconGap: 14,
    // Wie beim Nachrichtenmenü: Schwarz mit Alpha 70 und Blur 8.
    barrierColorTouch: scheme.scrim.withAlpha(70),
    barrierColorPointer: scheme.scrim.withAlpha(40),
    barrierBlur: 8,
    transitionDuration: const Duration(milliseconds: 160),
    titleColor: scheme.onSurface,
    textColor: scheme.onSurfaceVariant,
    iconColor: scheme.onSurfaceVariant,
    accentColor: scheme.primary,
    destructiveColor: scheme.error,
    onDestructiveColor: scheme.onError,
    toastColor: scheme.surfaceContainerHighest,
    onToastColor: scheme.onSurface,
    toastIconColor: scheme.primary,
    toastActionColor: scheme.primary,
    toastRadius: 14,
    toastElevation: 6,
    toastInset: const EdgeInsets.fromLTRB(12, 4, 12, 12),
  );

  /// Der Stil im aktuellen Theme; ohne registrierten Stil (etwa in Tests mit
  /// nacktem `MaterialApp`) aus dessen Farbschema.
  static PopupStyle of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<PopupStyle>() ??
        PopupStyle.fromScheme(theme.colorScheme);
  }

  /// Touchscreen-Plattform: dort liegt der Hintergrund unscharf hinter
  /// Dialogen, Menüeinträge sind höher.
  static bool isTouch(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.iOS ||
        TargetPlatform.android ||
        TargetPlatform.fuchsia => true,
        TargetPlatform.macOS ||
        TargetPlatform.linux ||
        TargetPlatform.windows => false,
      };

  /// Radius der Menü-Karten am Touchscreen bzw. am Zeiger.
  double menuRadius(BuildContext context) =>
      isTouch(context) ? menuRadiusTouch : menuRadiusPointer;

  EdgeInsets entryPadding(BuildContext context) =>
      isTouch(context) ? entryPaddingTouch : entryPaddingPointer;

  /// Die Schriften, die `ThemeData` zu [scheme] wählt; gebraucht, solange
  /// das Theme noch gebaut wird.
  static TextTheme textThemeFor(ColorScheme scheme) {
    final typography = Typography.material2021(
      platform: defaultTargetPlatform,
      colorScheme: scheme,
    );
    return scheme.brightness == Brightness.dark
        ? typography.white
        : typography.black;
  }

  /// Toasts: alle `SnackBar(...)` der App bekommen so den Stil der Karten,
  /// ohne dass ein Aufrufer etwas setzt. [width] begrenzt sie am Desktop.
  SnackBarThemeData snackBarTheme(
    TextTheme text, {
    double? width,
    bool? showCloseIcon,
  }) => SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    width: width,
    showCloseIcon: showCloseIcon,
    backgroundColor: toastColor,
    contentTextStyle: text.bodyMedium?.copyWith(color: onToastColor),
    actionTextColor: toastActionColor,
    disabledActionTextColor: textColor,
    closeIconColor: textColor,
    elevation: toastElevation,
    insetPadding: toastInset,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(toastRadius),
    ),
  );

  /// Dialoge, die noch selbst `AlertDialog` oder `SimpleDialog` bauen,
  /// sehen damit aus wie die eigene Dialog-Karte (nur ohne Blur dahinter).
  DialogThemeData dialogTheme(TextTheme text) => DialogThemeData(
    backgroundColor: cardColor,
    surfaceTintColor: cardColor,
    elevation: elevation,
    shadowColor: shadowColor,
    insetPadding: dialogInset,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(dialogRadius),
    ),
    titleTextStyle: text.titleLarge?.copyWith(color: titleColor),
    contentTextStyle: text.bodyMedium?.copyWith(color: textColor),
  );

  @override
  PopupStyle copyWith({
    Color? cardColor,
    Color? shadowColor,
    double? elevation,
    double? dialogRadius,
    double? menuRadiusTouch,
    double? menuRadiusPointer,
    double? dialogMaxWidth,
    double? loadingMaxWidth,
    double? menuMaxWidth,
    double? sheetMaxWidth,
    EdgeInsets? dialogPadding,
    EdgeInsets? dialogInset,
    double? titleGap,
    double? actionsGap,
    double? actionSpacing,
    EdgeInsets? entryPaddingTouch,
    EdgeInsets? entryPaddingPointer,
    double? entryIconSize,
    double? entryIconGap,
    Color? barrierColorTouch,
    Color? barrierColorPointer,
    double? barrierBlur,
    Duration? transitionDuration,
    Color? titleColor,
    Color? textColor,
    Color? iconColor,
    Color? accentColor,
    Color? destructiveColor,
    Color? onDestructiveColor,
    Color? toastColor,
    Color? onToastColor,
    Color? toastIconColor,
    Color? toastActionColor,
    double? toastRadius,
    double? toastElevation,
    EdgeInsets? toastInset,
  }) => PopupStyle(
    cardColor: cardColor ?? this.cardColor,
    shadowColor: shadowColor ?? this.shadowColor,
    elevation: elevation ?? this.elevation,
    dialogRadius: dialogRadius ?? this.dialogRadius,
    menuRadiusTouch: menuRadiusTouch ?? this.menuRadiusTouch,
    menuRadiusPointer: menuRadiusPointer ?? this.menuRadiusPointer,
    dialogMaxWidth: dialogMaxWidth ?? this.dialogMaxWidth,
    loadingMaxWidth: loadingMaxWidth ?? this.loadingMaxWidth,
    menuMaxWidth: menuMaxWidth ?? this.menuMaxWidth,
    sheetMaxWidth: sheetMaxWidth ?? this.sheetMaxWidth,
    dialogPadding: dialogPadding ?? this.dialogPadding,
    dialogInset: dialogInset ?? this.dialogInset,
    titleGap: titleGap ?? this.titleGap,
    actionsGap: actionsGap ?? this.actionsGap,
    actionSpacing: actionSpacing ?? this.actionSpacing,
    entryPaddingTouch: entryPaddingTouch ?? this.entryPaddingTouch,
    entryPaddingPointer: entryPaddingPointer ?? this.entryPaddingPointer,
    entryIconSize: entryIconSize ?? this.entryIconSize,
    entryIconGap: entryIconGap ?? this.entryIconGap,
    barrierColorTouch: barrierColorTouch ?? this.barrierColorTouch,
    barrierColorPointer: barrierColorPointer ?? this.barrierColorPointer,
    barrierBlur: barrierBlur ?? this.barrierBlur,
    transitionDuration: transitionDuration ?? this.transitionDuration,
    titleColor: titleColor ?? this.titleColor,
    textColor: textColor ?? this.textColor,
    iconColor: iconColor ?? this.iconColor,
    accentColor: accentColor ?? this.accentColor,
    destructiveColor: destructiveColor ?? this.destructiveColor,
    onDestructiveColor: onDestructiveColor ?? this.onDestructiveColor,
    toastColor: toastColor ?? this.toastColor,
    onToastColor: onToastColor ?? this.onToastColor,
    toastIconColor: toastIconColor ?? this.toastIconColor,
    toastActionColor: toastActionColor ?? this.toastActionColor,
    toastRadius: toastRadius ?? this.toastRadius,
    toastElevation: toastElevation ?? this.toastElevation,
    toastInset: toastInset ?? this.toastInset,
  );

  @override
  PopupStyle lerp(PopupStyle? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    double d(double a, double b) => lerpDouble(a, b, t)!;
    EdgeInsets e(EdgeInsets a, EdgeInsets b) => EdgeInsets.lerp(a, b, t)!;
    return PopupStyle(
      cardColor: c(cardColor, other.cardColor),
      shadowColor: c(shadowColor, other.shadowColor),
      elevation: d(elevation, other.elevation),
      dialogRadius: d(dialogRadius, other.dialogRadius),
      menuRadiusTouch: d(menuRadiusTouch, other.menuRadiusTouch),
      menuRadiusPointer: d(menuRadiusPointer, other.menuRadiusPointer),
      dialogMaxWidth: d(dialogMaxWidth, other.dialogMaxWidth),
      loadingMaxWidth: d(loadingMaxWidth, other.loadingMaxWidth),
      menuMaxWidth: d(menuMaxWidth, other.menuMaxWidth),
      sheetMaxWidth: d(sheetMaxWidth, other.sheetMaxWidth),
      dialogPadding: e(dialogPadding, other.dialogPadding),
      dialogInset: e(dialogInset, other.dialogInset),
      titleGap: d(titleGap, other.titleGap),
      actionsGap: d(actionsGap, other.actionsGap),
      actionSpacing: d(actionSpacing, other.actionSpacing),
      entryPaddingTouch: e(entryPaddingTouch, other.entryPaddingTouch),
      entryPaddingPointer: e(entryPaddingPointer, other.entryPaddingPointer),
      entryIconSize: d(entryIconSize, other.entryIconSize),
      entryIconGap: d(entryIconGap, other.entryIconGap),
      barrierColorTouch: c(barrierColorTouch, other.barrierColorTouch),
      barrierColorPointer: c(barrierColorPointer, other.barrierColorPointer),
      barrierBlur: d(barrierBlur, other.barrierBlur),
      transitionDuration: t < 0.5
          ? transitionDuration
          : other.transitionDuration,
      titleColor: c(titleColor, other.titleColor),
      textColor: c(textColor, other.textColor),
      iconColor: c(iconColor, other.iconColor),
      accentColor: c(accentColor, other.accentColor),
      destructiveColor: c(destructiveColor, other.destructiveColor),
      onDestructiveColor: c(onDestructiveColor, other.onDestructiveColor),
      toastColor: c(toastColor, other.toastColor),
      onToastColor: c(onToastColor, other.onToastColor),
      toastIconColor: c(toastIconColor, other.toastIconColor),
      toastActionColor: c(toastActionColor, other.toastActionColor),
      toastRadius: d(toastRadius, other.toastRadius),
      toastElevation: d(toastElevation, other.toastElevation),
      toastInset: e(toastInset, other.toastInset),
    );
  }
}
