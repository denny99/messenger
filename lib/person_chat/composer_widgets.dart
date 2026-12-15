import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/emoji_picker_dialog.dart';
import 'package:fluffychat/pages/chat/recording_view_model.dart';
import 'package:fluffychat/pages/chat/sticker_picker_dialog.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/recent_stickers_store.dart';
import 'package:fluffychat/widgets/hover_builder.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_actions.dart';
import 'composer_logic.dart';
import 'gif_picker.dart';
import 'giphy.dart';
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
    return AnimatedContainer(
      duration: FluffyThemes.animationDuration,
      curve: FluffyThemes.animationCurve,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(),
      height: visible ? MediaQuery.sizeOf(context).height / 2 : 0,
      child: visible
          ? _RememberedTabs(
              store: Matrix.of(context).store,
              builder: (tabController) => Column(
                children: [
                  TabBar(
                    controller: tabController,
                    tabs: [
                      Tab(text: L10n.of(context).emojis),
                      Tab(text: L10n.of(context).stickers),
                      // Messenger (GIFs): Suche über Giphy.
                      const Tab(text: 'GIFs'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: tabController,
                      children: [
                        // Messenger: upstream-PR #3450, Emoji-Auswahl mit
                        // Suche im Tab „Zuletzt“.
                        EmojiPickerDialog(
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
                        ),
                        StickerPickerDialog(
                          room: room,
                          onSelected: (sticker) {
                            // Messenger: upstream-PR #3482, zuletzt benutzte
                            // Sticker.
                            final store = Matrix.of(context).store;
                            onStickerSent();
                            sendSticker(context, room, sticker)
                                .then((sent) async {
                                  if (!sent) return;
                                  await RecentStickersStore.add(
                                    store,
                                    room.client.userID,
                                    sticker.url,
                                  );
                                })
                                .catchError(
                                  (Object e, StackTrace s) =>
                                      Logs().w('Sticker nicht gesendet', e, s),
                                );
                          },
                        ),
                        GifPicker(
                          client: room.client,
                          onSelected: (gif) {
                            final store = Matrix.of(context).store;
                            final key = GiphyClient.apiKeyOf(room.client);
                            if (key == null) return;
                            onStickerSent();
                            final giphy = GiphyClient(key);
                            sendGif(context, room, gif, giphy)
                                .then((sent) async {
                                  if (sent) {
                                    await addRecentGif(store, room.client, gif);
                                  }
                                })
                                .catchError(
                                  (Object e) => Logs().w(
                                    'GIF nicht gesendet: ${e.runtimeType}',
                                  ),
                                )
                                .whenComplete(giphy.close);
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

/// Messenger (Eingabe): Die Auswahl öffnet mit dem zuletzt benutzten Tab
/// (Emojis, Sticker oder GIFs); gemerkt auf dem Gerät.
class _RememberedTabs extends StatefulWidget {
  final SharedPreferences store;
  final Widget Function(TabController controller) builder;

  const _RememberedTabs({required this.store, required this.builder});

  static const storeKey = 'com.deltastone.emoji_picker_tab';
  static const length = 3;

  @override
  State<_RememberedTabs> createState() => _RememberedTabsState();
}

class _RememberedTabsState extends State<_RememberedTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    final saved = widget.store.getInt(_RememberedTabs.storeKey) ?? 0;
    _controller = TabController(
      length: _RememberedTabs.length,
      initialIndex: saved.clamp(0, _RememberedTabs.length - 1),
      vsync: this,
    )..addListener(_save);
  }

  void _save() {
    if (_controller.indexIsChanging) return;
    widget.store.setInt(_RememberedTabs.storeKey, _controller.index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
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
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 280),
      items: [
        if (onDeleteOnReadChanged != null) ...[
          PopupMenuItem<Object>(
            value: toggleDeleteOnRead,
            height: 44,
            child: _optionRow(
              context,
              deleteOnRead
                  ? Icons.local_fire_department
                  : Icons.local_fire_department_outlined,
              'Nach dem Lesen löschen',
              iconColor: deleteOnRead
                  ? Theme.of(context).colorScheme.error
                  : null,
              trailing: deleteOnRead ? const Icon(Icons.check, size: 18) : null,
            ),
          ),
          if (onSchedule != null) const PopupMenuDivider(height: 8),
        ],
        if (onSchedule != null) ...[
          for (final preset in schedulePresets(now))
            PopupMenuItem<Object>(
              value: preset,
              height: 44,
              child: _optionRow(
                context,
                Icons.schedule_outlined,
                preset.label,
                // „In einer Stunde“ nennt die Uhrzeit nicht selbst.
                trailing: preset.label.contains(':')
                    ? null
                    : Text(
                        formatScheduleTime(
                          preset.sendAt,
                          now,
                        ).replaceFirst('heute ', ''),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
              ),
            ),
          PopupMenuItem<Object>(
            value: custom,
            height: 44,
            child: _optionRow(
              context,
              Icons.edit_calendar_outlined,
              'Später senden …',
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

  /// Eine Zeile im Sendeoptionen-Menü: Symbol, Text, rechts optional mehr.
  Widget _optionRow(
    BuildContext context,
    IconData icon,
    String label, {
    Color? iconColor,
    Widget? trailing,
  }) => Row(
    children: [
      Icon(icon, size: 20, color: iconColor),
      const SizedBox(width: 12),
      Expanded(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      ?trailing,
    ],
  );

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
    // Wie bei Signal: eine Pille aus Senden und Chevron, durch einen feinen
    // Strich getrennt.
    final fg = theme.onBubbleColor;
    return Material(
      color: theme.bubbleColor,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 40,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: flame
                  ? '${L10n.of(context).send} (wird nach dem Lesen gelöscht)'
                  : L10n.of(context).send,
              child: InkWell(
                key: const Key('person_chat_send_button'),
                onTap: onSend,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  child: Badge(
                    isLabelVisible: flame,
                    backgroundColor: theme.colorScheme.error,
                    label: const Icon(
                      Icons.local_fire_department,
                      size: 10,
                      color: Colors.white,
                    ),
                    child: Icon(Icons.send_outlined, color: fg, size: 22),
                  ),
                ),
              ),
            ),
            Container(width: 1, height: 22, color: fg.withAlpha(70)),
            Builder(
              builder: (context) => Tooltip(
                message: 'Sendeoptionen',
                child: InkWell(
                  key: const Key('person_chat_send_options'),
                  onTap: () => _openOptions(context),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, right: 8),
                    child: Icon(Icons.expand_less, color: fg, size: 20),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
