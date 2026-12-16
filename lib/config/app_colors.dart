import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: Farben, die das [ColorScheme] nicht kennt, etwa „OK“ und
/// „Warnung“, die Kacheln im Fenster „Anhängen“ und der schwarze Grund unter
/// Bildern und Videos, die Farben der Netze.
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

  /// Netzfarben: der Streifen an den Blasen im gemischten Personen-Chat
  /// (`lib/person_chat/channel_colors.dart`). Markenfarben, nicht zur
  /// Grundfarbe hin verschoben, damit WhatsApp grün bleibt; je Modus im Ton,
  /// der auf der Fläche des Verlaufs und den Blasen der anderen trägt. E-Mail
  /// und Matrix haben keine eigene Farbe, sie nehmen `tertiary` bzw. `primary`.
  final Color networkWhatsapp;
  final Color networkSignal;
  final Color networkTelegram;
  final Color networkDiscord;
  final Color networkGoogleChat;
  final Color networkSteam;
  final Color networkTeamspeak;
  final Color networkClaude;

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
    required this.networkWhatsapp,
    required this.networkSignal,
    required this.networkTelegram,
    required this.networkDiscord,
    required this.networkGoogleChat,
    required this.networkSteam,
    required this.networkTeamspeak,
    required this.networkClaude,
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
  static const Color _networkWhatsappSeed = Color(0xFF25D366);
  static const Color _networkSignalSeed = Color(0xFF3A76F0);
  static const Color _networkTelegramSeed = Color(0xFF26A5E4);
  static const Color _networkDiscordSeed = Color(0xFF5865F2);
  static const Color _networkGoogleChatSeed = Color(0xFF00A693);
  static const Color _networkSteamSeed = Color(0xFF2A475E);
  static const Color _networkTeamspeakSeed = Color(0xFF6E7FB0);
  static const Color _networkClaudeSeed = Color(0xFFD97757);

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
    // Markenfarbe ohne Verschiebung zur Grundfarbe, nur im Ton angepasst. In
    // hell nicht dunkler als nötig: der Ton für Text ließe WhatsApp fast
    // schwarz-grün aussehen, für einen Streifen reicht mittlere Helligkeit.
    Color brand(Color seed) {
      final color = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      ).primary;
      final hsl = HSLColor.fromColor(color);
      return brightness == Brightness.light && hsl.lightness < 0.38
          ? hsl.withLightness(0.38).toColor()
          : color;
    }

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
      networkWhatsapp: brand(_networkWhatsappSeed),
      networkSignal: brand(_networkSignalSeed),
      networkTelegram: brand(_networkTelegramSeed),
      networkDiscord: brand(_networkDiscordSeed),
      networkGoogleChat: brand(_networkGoogleChatSeed),
      networkSteam: brand(_networkSteamSeed),
      networkTeamspeak: brand(_networkTeamspeakSeed),
      networkClaude: brand(_networkClaudeSeed),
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
    Color? networkWhatsapp,
    Color? networkSignal,
    Color? networkTelegram,
    Color? networkDiscord,
    Color? networkGoogleChat,
    Color? networkSteam,
    Color? networkTeamspeak,
    Color? networkClaude,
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
    networkWhatsapp: networkWhatsapp ?? this.networkWhatsapp,
    networkSignal: networkSignal ?? this.networkSignal,
    networkTelegram: networkTelegram ?? this.networkTelegram,
    networkDiscord: networkDiscord ?? this.networkDiscord,
    networkGoogleChat: networkGoogleChat ?? this.networkGoogleChat,
    networkSteam: networkSteam ?? this.networkSteam,
    networkTeamspeak: networkTeamspeak ?? this.networkTeamspeak,
    networkClaude: networkClaude ?? this.networkClaude,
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
      networkWhatsapp: mix(networkWhatsapp, other.networkWhatsapp),
      networkSignal: mix(networkSignal, other.networkSignal),
      networkTelegram: mix(networkTelegram, other.networkTelegram),
      networkDiscord: mix(networkDiscord, other.networkDiscord),
      networkGoogleChat: mix(networkGoogleChat, other.networkGoogleChat),
      networkSteam: mix(networkSteam, other.networkSteam),
      networkTeamspeak: mix(networkTeamspeak, other.networkTeamspeak),
      networkClaude: mix(networkClaude, other.networkClaude),
    );
  }
}

/// Messenger: `theme.appColors` für Stellen, die nur ein [ThemeData] haben.
extension AppColorsTheme on ThemeData {
  AppColors get appColors =>
      extension<AppColors>() ?? AppColors.from(colorScheme, brightness);
}
