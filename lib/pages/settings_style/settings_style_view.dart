// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ui';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/state_message.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_icon.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:fluffychat/utils/account_config.dart';
import 'package:fluffychat/utils/color_value.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/layouts/max_width_body.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../config/app_config.dart';
import 'settings_style.dart';

class SettingsStyleView extends StatelessWidget {
  final SettingsStyleController controller;

  const SettingsStyleView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    const colorPickerSize = 32.0;
    final client = Matrix.of(context).client;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !FluffyThemes.isColumnMode(context),
        centerTitle: FluffyThemes.isColumnMode(context),
        title: Text(L10n.of(context).changeTheme),
      ),
      backgroundColor: theme.colorScheme.surface,
      body: MaxWidthBody(
        child: Column(
          crossAxisAlignment: .stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: SegmentedButton<ThemeMode>(
                selected: {controller.currentTheme},
                onSelectionChanged: (selected) =>
                    controller.switchTheme(selected.single),
                segments: [
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text(L10n.of(context).lightTheme),
                    icon: const Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text(L10n.of(context).darkTheme),
                    icon: const Icon(Icons.dark_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text(L10n.of(context).systemTheme),
                    icon: const Icon(Icons.auto_mode_outlined),
                  ),
                ],
              ),
            ),
            Divider(color: theme.dividerColor),
            ListTile(
              title: Text(
                L10n.of(context).setColorTheme,
                style: TextStyle(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            DynamicColorBuilder(
              builder: (light, dark) {
                final systemColor =
                    Theme.of(context).brightness == Brightness.light
                    ? light?.primary
                    : dark?.primary;
                final colors = [
                  null,
                  AppConfig.chatColor,
                  ...AppColors.seedChoices,
                ];
                if (systemColor == null) {
                  colors.remove(null);
                }
                return GridView.builder(
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 64,
                  ),
                  itemCount: colors.length,
                  itemBuilder: (context, i) {
                    final color = colors[i];
                    return Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Tooltip(
                        message: color == null
                            ? L10n.of(context).systemTheme
                            : '#${color.hexValue.toRadixString(16).toUpperCase()}',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(colorPickerSize),
                          onTap: () => controller.setChatColor(color),
                          child: Material(
                            color: color ?? systemColor,
                            elevation: 6,
                            borderRadius: BorderRadius.circular(
                              colorPickerSize,
                            ),
                            // Messenger: der Haken ploppt beim Wählen auf.
                            child: SizedBox(
                              width: colorPickerSize,
                              height: colorPickerSize,
                              child: MotionPop(
                                visible: controller.currentColor == color,
                                child: Center(
                                  child: Icon(
                                    Icons.check,
                                    size: 16,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            Divider(color: theme.dividerColor),
            ListTile(
              title: Text(
                L10n.of(context).messagesStyle,
                style: TextStyle(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            StreamBuilder(
              stream: client.onSync.stream.where(
                (syncUpdate) =>
                    syncUpdate.accountData?.any(
                      (accountData) =>
                          accountData.type ==
                          ApplicationAccountConfigExtension.accountDataKey,
                    ) ??
                    false,
              ),
              builder: (context, snapshot) {
                final accountConfig = client.applicationAccountConfig;

                return Column(
                  mainAxisSize: .min,
                  children: [
                    MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(
                          AppSettings.fontSizeFactor.value,
                        ),
                      ),
                      child: AnimatedContainer(
                        duration: FluffyThemes.animationDuration,
                        curve: FluffyThemes.animationCurve,
                        decoration: const BoxDecoration(),
                        clipBehavior: Clip.hardEdge,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (accountConfig.wallpaperUrl != null)
                              Opacity(
                                opacity: controller.wallpaperOpacity,
                                child: ImageFiltered(
                                  imageFilter: ImageFilter.blur(
                                    sigmaX: controller.wallpaperBlur,
                                    sigmaY: controller.wallpaperBlur,
                                  ),
                                  child: MxcImage(
                                    key: ValueKey(accountConfig.wallpaperUrl),
                                    uri: accountConfig.wallpaperUrl,
                                    fit: BoxFit.cover,
                                    isThumbnail: true,
                                    width: FluffyThemes.columnWidth * 2,
                                    height: 212,
                                  ),
                                ),
                              ),
                            Column(
                              mainAxisSize: .min,
                              children: [
                                const SizedBox(height: 16),
                                StateMessage(
                                  Event(
                                    eventId: EventId('style_dummy'),
                                    room: Room(
                                      id: RoomId('!style_dummy'),
                                      client: client,
                                    ),
                                    content: {'membership': 'join'},
                                    type: EventTypes.RoomMember,
                                    senderId: client.userID!,
                                    originServerTs: DateTime.now(),
                                    stateKey: client.userID,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.only(
                                    left: 12 + 12 + Avatar.defaultSize,
                                    right: 12,
                                    top: accountConfig.wallpaperUrl == null
                                        ? 0
                                        : 12,
                                    bottom: 12,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: theme.bubbleColor,
                                      borderRadius: BorderRadius.circular(
                                        AppConfig.borderRadius,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Text(
                                        'Lorem ipsum dolor sit amet, consetetur sadipscing elitr, sed diam nonumy eirmod tempor',
                                        style: TextStyle(
                                          color: theme.onBubbleColor,
                                          fontSize: AppConfig.messageFontSize,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: 12,
                                      left: 12,
                                      top: accountConfig.wallpaperUrl == null
                                          ? 0
                                          : 12,
                                      bottom: 12,
                                    ),
                                    child: Material(
                                      color: theme
                                          .colorScheme
                                          .surfaceContainerHigh,
                                      borderRadius: BorderRadius.circular(
                                        AppConfig.borderRadius,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        child: Text(
                                          'Lorem ipsum dolor sit amet',
                                          style: TextStyle(
                                            color: theme.colorScheme.onSurface,
                                            fontSize: AppConfig.messageFontSize,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(color: theme.dividerColor),
                    ListTile(
                      title: TextButton.icon(
                        style: TextButton.styleFrom(
                          backgroundColor: theme.colorScheme.secondaryContainer,
                          foregroundColor:
                              theme.colorScheme.onSecondaryContainer,
                        ),
                        onPressed: controller.setWallpaper,
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(L10n.of(context).setWallpaper),
                      ),
                      // Messenger: Löschen und die Regler kommen und gehen
                      // weich mit dem Hintergrundbild.
                      trailing: MotionPop(
                        visible: accountConfig.wallpaperUrl != null,
                        child: IconButton(
                          icon: const Icon(Icons.delete_outlined),
                          color: theme.colorScheme.error,
                          onPressed: controller.deleteChatWallpaper,
                        ),
                      ),
                    ),
                    MotionReveal(
                      child: accountConfig.wallpaperUrl == null
                          ? null
                          : Column(
                              crossAxisAlignment: .stretch,
                              mainAxisSize: .min,
                              children: [
                                ListTile(title: Text(L10n.of(context).opacity)),
                                Slider.adaptive(
                                  min: 0.1,
                                  max: 1.0,
                                  divisions: 9,
                                  semanticFormatterCallback: (d) =>
                                      d.toString(),
                                  value: controller.wallpaperOpacity,
                                  onChanged: controller.updateWallpaperOpacity,
                                  onChangeEnd: controller.saveWallpaperOpacity,
                                ),
                                ListTile(title: Text(L10n.of(context).blur)),
                                Slider.adaptive(
                                  min: 0.0,
                                  max: 10.0,
                                  divisions: 10,
                                  semanticFormatterCallback: (d) =>
                                      d.toString(),
                                  value: controller.wallpaperBlur,
                                  onChanged: controller.updateWallpaperBlur,
                                  onChangeEnd: controller.saveWallpaperBlur,
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
            // Messenger: Saison-Look, die animierte Szene statt des Hintergrundbilds.
            Divider(color: theme.dividerColor),
            _SeasonLookSettings(controller),
            // Messenger: Effekte im Chat (lib/person_chat/send_effects.dart).
            SwitchListTile.adaptive(
              title: Text(L10n.of(context).chatEffects),
              subtitle: Text(L10n.of(context).chatEffectsHint),
              value: AppSettings.chatEffects.value,
              onChanged: controller.setChatEffects,
            ),
            ListTile(
              title: Text(L10n.of(context).fontSize),
              trailing: Text('× ${AppSettings.fontSizeFactor.value}'),
            ),
            Slider.adaptive(
              min: 0.5,
              max: 2.5,
              divisions: 20,
              value: AppSettings.fontSizeFactor.value,
              semanticFormatterCallback: (d) => d.toString(),
              onChanged: controller.changeFontSizeFactor,
            ),
          ],
        ),
      ),
    );
  }
}

/// Schalter „Saison-Look“, Auswahl der Szene und eine kleine Live-Vorschau.
class _SeasonLookSettings extends StatelessWidget {
  final SettingsStyleController controller;

  const _SeasonLookSettings(this.controller);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final now = DateTime.now();
    final enabled = SeasonLook.enabled;
    return Column(
      crossAxisAlignment: .stretch,
      mainAxisSize: .min,
      children: [
        SwitchListTile.adaptive(
          title: Text(l10n.seasonLook),
          subtitle: Text(l10n.seasonLookNow(seasonLabel(l10n, seasonFor(now)))),
          value: enabled,
          onChanged: controller.setSeasonLook,
        ),
        if (SeasonIcon.supported)
          _SeasonIconTile(
            season: seasonFor(now),
            lookOn: enabled,
            onChanged: controller.setSeasonIcon,
          ),
        // Auswahl und Vorschau klappen mit dem Schalter weich auf und zu;
        // eine andere Szene blendet in der Vorschau über (SeasonSceneView).
        MotionReveal(
          child: !enabled
              ? null
              : Column(
                  crossAxisAlignment: .stretch,
                  mainAxisSize: .min,
                  children: [
                    ListTile(
                      title: Text(l10n.seasonLookScene),
                      trailing: Material(
                        borderRadius: BorderRadius.circular(
                          AppConfig.borderRadius / 2,
                        ),
                        color: theme.colorScheme.onInverseSurface,
                        child: DropdownButton<String>(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          borderRadius: BorderRadius.circular(
                            AppConfig.borderRadius / 2,
                          ),
                          underline: const SizedBox.shrink(),
                          value:
                              SeasonLook.previewSeason?.name ?? SeasonLook.auto,
                          items: [
                            DropdownMenuItem(
                              value: SeasonLook.auto,
                              child: Text(l10n.seasonLookAuto),
                            ),
                            for (final season in Season.values)
                              DropdownMenuItem(
                                value: season.name,
                                child: Text(seasonLabel(l10n, season)),
                              ),
                          ],
                          onChanged: controller.setSeasonPreview,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Semantics(
                        label: l10n.seasonLookPreview,
                        image: true,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppConfig.borderRadius,
                          ),
                          child: SizedBox(
                            height: 160,
                            child: SeasonSceneView(
                              season: SeasonLook.seasonAt(now),
                              dark: theme.brightness == Brightness.dark,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Schalter „App-Symbol nach Saison“ mit dem Symbol der Saison des Kalenders; aus, solange der Saison-Look aus ist.
class _SeasonIconTile extends StatelessWidget {
  final Season season;
  final bool lookOn;
  final ValueChanged<bool> onChanged;

  const _SeasonIconTile({
    required this.season,
    required this.lookOn,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    const size = 40.0;
    return SwitchListTile.adaptive(
      secondary: Semantics(
        label: l10n.seasonIconPreview(seasonLabel(l10n, season)),
        image: true,
        // Blass, solange der Saison-Look aus ist; ein Wechsel blendet weich,
        // eine andere Saison blendet über.
        child: AnimatedOpacity(
          opacity: lookOn ? 1 : 0.5,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.curve,
          child: MotionSwitcher(
            scale: 0.9,
            child: ClipRRect(
              key: ValueKey(season),
              // Ecken wie beim App-Symbol am iPhone (etwa 22 % der Kante).
              borderRadius: BorderRadius.circular(size * 0.225),
              child: Image.asset(
                'assets/logo/seasons/png/${season.name}.png',
                width: size,
                height: size,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
      title: Text(l10n.seasonIcon),
      subtitle: Text(
        defaultTargetPlatform == TargetPlatform.macOS
            ? l10n.seasonIconHintMac
            : l10n.seasonIconHint,
      ),
      value: SeasonIcon.enabled,
      onChanged: lookOn ? onChanged : null,
    );
  }
}
