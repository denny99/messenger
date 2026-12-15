import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/recording_view_model.dart';
import 'package:fluffychat/pages/chat/sticker_picker_dialog.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/hover_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'composer_actions.dart';
import 'composer_logic.dart';
import 'scheduled_messages_bar.dart';

/// Emoji- und Sticker-Auswahl unter dem Eingabefeld, wie `ChatEmojiPicker`
/// im früheren Einzelchat, aber an einem [TextEditingController] und dem
/// gewählten Kanal statt am ChatController.
class ComposerEmojiPicker extends StatelessWidget {
  final bool visible;
  final TextEditingController controller;

  /// Raum, in den Sticker gehen (der gewählte Kanal).
  final Room room;

  /// Nach einem Sticker: Auswahl schließen.
  final VoidCallback onStickerSent;

  /// Nach jeder Änderung am Text (das Feld meldet sie nicht selbst).
  final VoidCallback onChanged;

  const ComposerEmojiPicker({
    required this.visible,
    required this.controller,
    required this.room,
    required this.onStickerSent,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      height: visible ? MediaQuery.sizeOf(context).height / 2 : 0,
      child: visible
          ? DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: L10n.of(context).emojis),
                      Tab(text: L10n.of(context).stickers),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        EmojiPicker(
                          onEmojiSelected: (_, emoji) {
                            controller.value = insertAtCursor(
                              controller.value,
                              emoji.emoji,
                            );
                            onChanged();
                          },
                          onBackspacePressed: () {
                            controller.value = deleteBeforeCursor(
                              controller.value,
                            );
                            onChanged();
                          },
                          config: Config(
                            locale: Localizations.localeOf(context),
                            emojiViewConfig: EmojiViewConfig(
                              noRecents: const _NoRecent(),
                              backgroundColor:
                                  theme.colorScheme.onInverseSurface,
                            ),
                            bottomActionBarConfig: const BottomActionBarConfig(
                              enabled: false,
                            ),
                            categoryViewConfig: CategoryViewConfig(
                              backspaceColor: theme.colorScheme.primary,
                              iconColor: theme.colorScheme.primary.withAlpha(
                                128,
                              ),
                              iconColorSelected: theme.colorScheme.primary,
                              indicatorColor: theme.colorScheme.primary,
                              backgroundColor: theme.colorScheme.surface,
                            ),
                            skinToneConfig: SkinToneConfig(
                              dialogBackgroundColor: Color.lerp(
                                theme.colorScheme.surface,
                                theme.colorScheme.primaryContainer,
                                0.75,
                              )!,
                              indicatorColor: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        StickerPickerDialog(
                          room: room,
                          onSelected: (sticker) {
                            onStickerSent();
                            sendSticker(context, room, sticker).catchError(
                              (Object e, StackTrace s) =>
                                  Logs().w('Sticker nicht gesendet', e, s),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}

/// Knopf rechts im Eingabefeld: Senden, oder bei leerem Feld wie im
/// früheren Einzelchat das Mikrofon für eine Sprachnachricht (auf dem Mac
/// per Klick, auf dem Handy lange drücken).
class ComposerSendButton extends StatelessWidget {
  /// Text oder Anhänge sind da und dürfen raus.
  final bool canSend;
  final VoidCallback onSend;

  /// Mikrofon statt Senden anbieten (leeres Feld, nichts in Bearbeitung).
  final bool offerVoice;
  final RecordingViewModelState recording;

  /// Raum, in den die Sprachnachricht geht (der gewählte Kanal).
  final Room room;

  /// Messenger (Später senden): lange drücken oder Rechtsklick auf Senden
  /// öffnet das Zeitmenü; `null`, wenn gerade nichts geplant werden kann.
  final ValueChanged<DateTime>? onSchedule;

  const ComposerSendButton({
    required this.canSend,
    required this.onSend,
    required this.offerVoice,
    required this.recording,
    required this.room,
    this.onSchedule,
    super.key,
  });

  Future<void> _schedule(BuildContext context) async {
    final sendAt = await showScheduleMenu(context);
    if (sendAt != null) onSchedule?.call(sendAt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeStyle = IconButton.styleFrom(
      backgroundColor: theme.bubbleColor,
      foregroundColor: theme.onBubbleColor,
    );
    if (offerVoice && PlatformInfos.platformCanRecord && !canSend) {
      if (recording.isRecording) {
        return IconButton(
          tooltip: L10n.of(context).voiceMessage,
          onPressed: null,
          icon: const Icon(Icons.mic),
        );
      }
      return HoverBuilder(
        builder: (context, hovered) => IconButton(
          key: const Key('person_chat_voice_button'),
          tooltip: L10n.of(context).voiceMessage,
          onPressed: hovered
              ? () => recording.startRecording(room)
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    showCloseIcon: true,
                    content: Text(
                      L10n.of(context).longPressToRecordVoiceMessage,
                    ),
                  ),
                ),
          onLongPress: () => recording.startRecording(room),
          style: activeStyle,
          icon: Icon(hovered ? Icons.mic : Icons.mic_none_outlined),
        ),
      );
    }
    final schedule = canSend && onSchedule != null;
    final button = IconButton(
      key: const Key('person_chat_send_button'),
      icon: const Icon(Icons.send_outlined),
      tooltip: schedule
          ? '${L10n.of(context).send} (lange drücken: später senden)'
          : L10n.of(context).send,
      onPressed: canSend ? onSend : null,
      onLongPress: schedule ? () => _schedule(context) : null,
      style: canSend ? activeStyle : null,
    );
    if (!schedule) return button;
    return GestureDetector(
      onSecondaryTap: () => _schedule(context),
      child: button,
    );
  }
}

/// Hinweis, wenn es noch keine zuletzt benutzten Emojis gibt (früher
/// `NoRecent` im Einzelchat).
class _NoRecent extends StatelessWidget {
  const _NoRecent();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(
          L10n.of(context).emoteKeyboardNoRecents,
          style: Theme.of(context).textTheme.bodyLarge,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
