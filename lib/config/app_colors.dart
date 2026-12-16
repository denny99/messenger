import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: Farben, die das [ColorScheme] nicht kennt, etwa „OK“ und
/// „Warnung“, die Kacheln im Fenster „Anhängen“ und der schwarze Grund unter
/// Bildern und Videos.
///
/// `FluffyThemes.buildTheme` hängt sie mit [AppColors.from] an das Theme,
/// Widgets holen sie mit [AppColors.of] oder `theme.appColors`. Nur diese
/// Datei (und `AppConfig.primaryColor`) enthält feste Farbwerte; der
/// Wächter-Test `test/config/no_hardcoded_colors_test.dart` prüft das.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// OK, verbunden, verifiziert.
  final Color success;
  final Color onSuccess;

  /// Warnung, unverifiziert, Achtung.
  final Color warning;
  final Color onWarning;

  /// Symbolfarben der Kacheln im Fenster „Anhängen“
  /// (`lib/person_chat/attach_panel.dart`).
  final Color attachMedia;
  final Color attachLocation;
  final Color attachDocument;
  final Color attachPoll;
  final Color attachVideo;

  /// Grund unter Bildern und Videos und was darauf steht (Symbole, Dauer,
  /// Spoiler). Bleibt in hell und dunkel schwarz bzw. weiß.
  final Color mediaBackground;
  final Color onMedia;

  /// Stecknadel auf der Karte. Die OpenStreetMap-Kacheln sind immer hell,
  /// deshalb in beiden Modi der Ton für hell.
  final Color mapMarker;

  const AppColors({
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.attachMedia,
    required this.attachLocation,
    required this.attachDocument,
    required this.attachPoll,
    required this.attachVideo,
    required this.mediaBackground,
    required this.onMedia,
    required this.mapMarker,
  });

  /// Grundfarben, aus denen man in den Einstellungen das Farbschema wählt.
  static const List<Color> seedChoices = Colors.primaries;

  // Ausgangstöne. Sie werden zur Grundfarbe hin verschoben
  // ([ColorHarmonization.harmonizeWith]) und über [ColorScheme.fromSeed] für
  // hell und dunkel in Töne mit genug Kontrast umgerechnet.
  static const Color _successSeed = Color(0xFF4CAF50);
  static const Color _warningSeed = Color(0xFFFF9800);
  static const Color _mapMarkerSeed = Color(0xFFF44336);
  static const Color _attachMediaSeed = Color(0xFF5B9CF6);
  static const Color _attachLocationSeed = Color(0xFF4CC38A);
  static const Color _attachDocumentSeed = Color(0xFF3F8FDB);
  static const Color _attachPollSeed = Color(0xFFF2B33D);
  static const Color _attachVideoSeed = Color(0xFFE5484D);

  static final _cache = <(Color, Brightness), AppColors>{};

  /// Die Farben passend zu [scheme] (Grundfarbe) und [brightness].
  factory AppColors.from(ColorScheme scheme, Brightness brightness) =>
      _cache[(scheme.primary, brightness)] ??= _build(scheme, brightness);

  static AppColors _build(ColorScheme scheme, Brightness brightness) {
    ColorScheme tone(Color seed, [Brightness? forBrightness]) =>
        ColorScheme.fromSeed(
          seedColor: seed.harmonizeWith(scheme.primary),
          brightness: forBrightness ?? brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        );
    final success = tone(_successSeed);
    final warning = tone(_warningSeed);
    return AppColors(
      success: success.primary,
      onSuccess: success.onPrimary,
      warning: warning.primary,
      onWarning: warning.onPrimary,
      attachMedia: tone(_attachMediaSeed).primary,
      attachLocation: tone(_attachLocationSeed).primary,
      attachDocument: tone(_attachDocumentSeed).primary,
      attachPoll: tone(_attachPollSeed).primary,
      attachVideo: tone(_attachVideoSeed).primary,
      mediaBackground: Colors.black,
      onMedia: Colors.white,
      mapMarker: tone(_mapMarkerSeed, Brightness.light).primary,
    );
  }

  /// Die Farben des Themes an [context]. Fehlt die Extension (etwa in Tests
  /// mit einem schlichten `MaterialApp`), werden sie aus dessen Farbschema
  /// gerechnet.
  static AppColors of(BuildContext context) => Theme.of(context).appColors;

  @override
  AppColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? attachMedia,
    Color? attachLocation,
    Color? attachDocument,
    Color? attachPoll,
    Color? attachVideo,
    Color? mediaBackground,
    Color? onMedia,
    Color? mapMarker,
  }) => AppColors(
    success: success ?? this.success,
    onSuccess: onSuccess ?? this.onSuccess,
    warning: warning ?? this.warning,
    onWarning: onWarning ?? this.onWarning,
    attachMedia: attachMedia ?? this.attachMedia,
    attachLocation: attachLocation ?? this.attachLocation,
    attachDocument: attachDocument ?? this.attachDocument,
    attachPoll: attachPoll ?? this.attachPoll,
    attachVideo: attachVideo ?? this.attachVideo,
    mediaBackground: mediaBackground ?? this.mediaBackground,
    onMedia: onMedia ?? this.onMedia,
    mapMarker: mapMarker ?? this.mapMarker,
  );

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      success: mix(success, other.success),
      onSuccess: mix(onSuccess, other.onSuccess),
      warning: mix(warning, other.warning),
      onWarning: mix(onWarning, other.onWarning),
      attachMedia: mix(attachMedia, other.attachMedia),
      attachLocation: mix(attachLocation, other.attachLocation),
      attachDocument: mix(attachDocument, other.attachDocument),
      attachPoll: mix(attachPoll, other.attachPoll),
      attachVideo: mix(attachVideo, other.attachVideo),
      mediaBackground: mix(mediaBackground, other.mediaBackground),
      onMedia: mix(onMedia, other.onMedia),
      mapMarker: mix(mapMarker, other.mapMarker),
    );
  }
}

/// Messenger: `theme.appColors` für Stellen, die nur ein [ThemeData] haben.
extension AppColorsTheme on ThemeData {
  AppColors get appColors =>
      extension<AppColors>() ?? AppColors.from(colorScheme, brightness);
}
