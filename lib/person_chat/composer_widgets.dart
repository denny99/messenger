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
import 'scheduled_messages.dart';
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

  /// Messenger (Später senden): `null`, wenn gerade nichts geplant werden
  /// kann.
  final ValueChanged<DateTime>? onSchedule;

  /// Messenger (Nach dem Lesen löschen): gilt für die nächste Nachricht;
  /// [onDeleteOnReadChanged] `null`, wo es nicht geht (Mail, Bearbeiten).
  final bool deleteOnRead;
  final ValueChanged<bool>? onDeleteOnReadChanged;

  const ComposerSendButton({
    required this.canSend,
    required this.onSend,
    required this.offerVoice,
    required this.recording,
    required this.room,
    this.onSchedule,
    this.deleteOnRead = false,
    this.onDeleteOnReadChanged,
    super.key,
  });

  bool get _hasOptions =>
      canSend && (onSchedule != null || onDeleteOnReadChanged != null);

  /// Wie bei Signal: das Menü über dem Chevron neben Senden.
  Future<void> _openOptions(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy,
      overlay.size.width - topLeft.dx - box.size.width,
      overlay.size.height - topLeft.dy,
    );
    final now = DateTime.now();
    const toggleDeleteOnRead = 'delete_on_read';
    const custom = 'custom';
    final choice = await showMenu<Object>(
      context: context,
      position: position,
      popUpAnimationStyle: AnimationStyle.noAnimation,
      items: [
        if (onDeleteOnReadChanged != null) ...[
          CheckedPopupMenuItem<Object>(
            value: toggleDeleteOnRead,
            checked: deleteOnRead,
            child: const ListTile(
              leading: Icon(Icons.local_fire_department_outlined),
              title: Text('Nach dem Lesen löschen'),
              subtitle: Text('Nur die nächste Nachricht'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
          if (onSchedule != null) const PopupMenuDivider(),
        ],
        if (onSchedule != null) ...[
          const PopupMenuItem<Object>(
            enabled: false,
            child: Text('Später senden'),
          ),
          for (final preset in schedulePresets(now))
            PopupMenuItem<Object>(
              value: preset,
              child: ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: Text(preset.label),
                subtitle: Text(formatScheduleTime(preset.sendAt, now)),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          const PopupMenuItem<Object>(
            value: custom,
            child: ListTile(
              leading: Icon(Icons.edit_calendar_outlined),
              title: Text('Datum und Uhrzeit wählen …'),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ],
    );
    if (!context.mounted || choice == null) return;
    if (choice == toggleDeleteOnRead) {
      onDeleteOnReadChanged?.call(!deleteOnRead);
    } else if (choice is SchedulePreset) {
      onSchedule?.call(choice.sendAt);
    } else if (choice == custom) {
      final sendAt = await pickScheduleDateTime(context);
      if (sendAt != null) onSchedule?.call(sendAt);
    }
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
    final flame = canSend && deleteOnRead;
    final send = IconButton(
      key: const Key('person_chat_send_button'),
      icon: Badge(
        isLabelVisible: flame,
        backgroundColor: theme.colorScheme.error,
        label: const Icon(
          Icons.local_fire_department,
          size: 10,
          color: Colors.white,
        ),
        child: const Icon(Icons.send_outlined),
      ),
      tooltip: flame
          ? '${L10n.of(context).send} (wird nach dem Lesen gelöscht)'
          : L10n.of(context).send,
      onPressed: canSend ? onSend : null,
      style: canSend ? activeStyle : null,
    );
    if (!_hasOptions) return send;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        send,
        Builder(
          builder: (context) => SizedBox(
            width: 22,
            child: IconButton(
              key: const Key('person_chat_send_options'),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              tooltip: 'Sendeoptionen',
              icon: const Icon(Icons.expand_less, size: 20),
              onPressed: () => _openOptions(context),
            ),
          ),
        ),
      ],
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
