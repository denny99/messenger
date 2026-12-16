// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/linux_record_support.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../config/app_config.dart';

abstract class PlatformInfos {
  static bool get isWeb => kIsWeb;
  static bool get isLinux => !kIsWeb && Platform.isLinux;
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isMacOS => !kIsWeb && Platform.isMacOS;
  static bool get isIOS => !kIsWeb && Platform.isIOS;
  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static bool get isCupertinoStyle => isIOS || isMacOS;

  static bool get isMobile => isAndroid || isIOS;

  /// For desktops which don't support ChachedNetworkImage yet
  static bool get isBetaDesktop => isWindows || isLinux;

  static bool get isDesktop => isLinux || isWindows || isMacOS;

  static bool get usesTouchscreen => !isMobile;

  // Messenger: unter Linux spielt video_player_media_kit Videos ab, sobald
  // main.dart media_kit starten konnte (dann steht linuxVideoPlayerReady).
  static bool get supportsVideoPlayer =>
      !PlatformInfos.isWindows &&
      (!PlatformInfos.isLinux || linuxVideoPlayerReady);

  /// Setzt main.dart, wenn media_kit unter Linux bereit ist.
  static bool linuxVideoPlayerReady = false;

  static bool get supportsCustomImageResizer =>
      PlatformInfos.isWeb || PlatformInfos.isMobile;

  /// Web could also record in theory but currently creates broken opus
  // Messenger: Linux nimmt auf, wenn parecord und ffmpeg da sind.
  static bool get platformCanRecord =>
      (isMobile || isMacOS || (isLinux && LinuxRecordSupport.toolsAvailable));

  // Messenger: unter Linux liegt die PIN wie der Datenbank-Schlüssel per
  // libsecret im Schlüsselbund. Biometrie gibt es dort nicht (local_auth hat
  // keine Linux-Umsetzung); der Schalter dafür blendet sich von selbst aus.
  static bool get supportsAppLock =>
      (isMobile || isMacOS || (isLinux && canUseSecureStorage));

  /// In a snap without the password-manager-service plug connected, any
  /// libsecret call aborts the whole process with an uncaught C++ exception.
  static final bool canUseSecureStorage = () {
    if (!isLinux || !Platform.environment.containsKey('SNAP')) return true;
    try {
      // Exit code 1 means "not connected", anything else keeps the old behavior.
      return Process.runSync('snapctl', [
            'is-connected',
            'password-manager-service',
          ]).exitCode !=
          1;
    } catch (_) {
      return true;
    }
  }();

  static String get appDisplayName =>
      '${AppConfig.appName} ${isWeb ? 'web' : Platform.operatingSystem}${kReleaseMode ? '' : 'Debug'}';

  static Future<String> getVersion() async {
    var version = kIsWeb ? 'Web' : 'Unknown';
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
    return version;
  }

  static Future<void> showDialog(BuildContext context) async {
    final l10n = L10n.of(context);
    final version = await PlatformInfos.getVersion();
    if (!context.mounted) return;
    // Messenger (Dialog-Stil): statt showAboutDialog die gemeinsame
    // Dialog-Karte, mit denselben Einträgen und dem Knopf für die Lizenzen.
    final appIcon = ClipRRect(
      borderRadius: BorderRadius.circular(64),
      child: Image.asset(
        './assets/logo/mini/logo_mini.png',
        width: 64,
        height: 64,
      ),
    );
    showAppDialog<void>(
      context: context,
      builder: (context) => AppDialog(
        icon: appIcon,
        title: Center(child: Text(AppConfig.appName)),
        scrollable: true,
        onSubmit: () => Navigator.of(context).pop(),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.versionWithNumber(version)),
            TextButton.icon(
              onPressed: () => launchUrlString(AppConfig.sourceCodeUrl),
              icon: const Icon(Icons.source_outlined),
              label: Text(l10n.sourceCode),
            ),
            // Messenger: Herkunft des Forks.
            TextButton.icon(
              onPressed: () => launchUrlString(AppConfig.upstreamUrl),
              icon: const Icon(Icons.favorite_outline),
              label: Text(l10n.basedOnFluffyChat, textAlign: TextAlign.start),
            ),
            Builder(
              builder: (innerContext) {
                return TextButton.icon(
                  onPressed: () {
                    context.go('/logs');
                    Navigator.of(innerContext).pop();
                  },
                  icon: const Icon(Icons.list_outlined),
                  label: Text(l10n.logs),
                );
              },
            ),
            Builder(
              builder: (innerContext) {
                return TextButton.icon(
                  onPressed: () {
                    context.go('/configs');
                    Navigator.of(innerContext).pop();
                  },
                  icon: const Icon(Icons.settings_applications_outlined),
                  label: Text(l10n.advancedConfigs),
                );
              },
            ),
          ],
        ),
        actions: [
          AdaptiveDialogAction(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: AppConfig.appName,
              applicationIcon: appIcon,
            ),
            child: Text(l10n.aboutViewLicenses),
          ),
          AdaptiveDialogAction(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
  }
}
