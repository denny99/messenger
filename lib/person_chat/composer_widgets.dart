import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/emoji_picker_dialog.dart';
import 'package:fluffychat/pages/chat/recording_view_model.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/recent_stickers_store.dart';
import 'package:fluffychat/widgets/hover_builder.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_actions.dart';
import 'composer_logic.dart';
import 'gif_picker.dart';
import 'giphy.dart';
import 'scheduled_messages.dart';
import 'sticker_panel.dart';

/// Emoji- und Sticker-Auswahl unter dem Eingabefeld, wie `ChatEmojiPicker`
/// im früheren Einzelchat, aber an einem [TextEditingController] und dem
/// gewählten Kanal statt am ChatController.
class ComposerEmojiPicker extends StatelessWidget {
  final TextEditingController controller;

  /// Raum, in den Sticker gehen (der gewählte Kanal).
  final Room room;

  /// Nach einem Sticker: Auswahl schließen.
  final VoidCallback onStickerSent;

  /// Nach jeder Änderung am Text (das Feld meldet sie nicht selbst).
  final VoidCallback onChanged;

  /// Tab „Emojis“ zeigen. Handy und Tablet haben Emojis in der Tastatur,
  /// dort nur Sticker und GIFs (Wunsch von Denny, 16.12.2026).
  final bool showEmojis;

  /// Tabs „Sticker“ und „GIFs“ zeigen; nicht im Mail-Kanal, eine Mail
  /// trägt keine Sticker (Wunsch von Denny, 16.12.2026).
  final bool showStickersAndGifs;

  ComposerEmojiPicker({
    required this.controller,
    required this.room,
    required this.onStickerSent,
    required this.onChanged,
    bool? showEmojis,
    this.showStickersAndGifs = true,
    super.key,
  }) : showEmojis = showEmojis ?? composerShowsEmojiTab;

  @override
  Widget build(BuildContext context) {
    final tabs = [
      if (showEmojis) ComposerTab.emojis,
      if (showStickersAndGifs) ...[ComposerTab.stickers, ComposerTab.gifs],
    ];
    return _RememberedTabs(
      // Neu aufbauen, wenn sich die Tabs ändern (Kanal gewechselt).
      key: ValueKey(tabs.join(',')),
      store: Matrix.of(context).store,
      tabs: tabs,
      builder: (tabController) => Column(
        children: [
          TabBar(
            controller: tabController,
            tabs: [
              for (final tab in tabs)
                Tab(
                  text: switch (tab) {
                    ComposerTab.emojis => L10n.of(context).emojis,
                    ComposerTab.stickers => L10n.of(context).stickers,
                    // Messenger (GIFs): Suche über Giphy.
                    ComposerTab.gifs => L10n.of(context).personChatGifs,
                  },
                ),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: tabController,
              children: [
                // Messenger: upstream-PR #3450, Emoji-Auswahl mit
                // Suche im Tab „Zuletzt“.
                if (showEmojis)
                  EmojiPickerDialog(
                    // Messenger: Hintergrund wie das Sticker-Fenster.
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHigh,
                    onEmojiSelected: (_, emoji) {
                      controller.value = insertAtCursor(
                        controller.value,
                        emoji.emoji,
                      );
                      onChanged();
                    },
                    onBackspacePressed: () {
                      controller.value = deleteBeforeCursor(controller.value);
                      onChanged();
                    },
                  ),
                if (showStickersAndGifs) ...[
                  // Messenger (Sticker): eigener Sticker-Tab wie bei
                  // WhatsApp (sticker_panel.dart).
                  StickerPanel(
                    room: room,
                    // Am Desktop gleich tippen und mit Pfeiltasten wählen.
                    autofocus: !PlatformInfos.isMobile,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tabs der Auswahl unter dem Eingabefeld.
enum ComposerTab { emojis, stickers, gifs }

/// Ob die Auswahl einen Tab „Emojis“ hat: nur am Desktop (und im Web);
/// auf Handy und Tablet bringt die Tastatur Emojis selbst mit.
bool get composerShowsEmojiTab => !PlatformInfos.isMobile;

/// Index in [tabs], mit dem die Auswahl öffnet: der gemerkte Tab
/// ([savedName], sonst die alte Nummer [legacyIndex] in der Folge Emojis,
/// Sticker, GIFs), sonst oder wenn es ihn hier nicht gibt der erste.
int initialComposerTabIndex(
  List<ComposerTab> tabs, {
  String? savedName,
  int? legacyIndex,
}) {
  final saved = savedName != null
      ? ComposerTab.values.where((t) => t.name == savedName).firstOrNull
      : legacyIndex == null
      ? null
      : ComposerTab.values.elementAtOrNull(legacyIndex);
  final index = saved == null ? -1 : tabs.indexOf(saved);
  return index < 0 ? 0 : index;
}

/// Messenger (Eingabe): Die Auswahl öffnet mit dem zuletzt benutzten Tab
/// (Emojis, Sticker oder GIFs); gemerkt auf dem Gerät, nach Namen, weil
/// es je nach Gerät nicht dieselben Tabs gibt.
class _RememberedTabs extends StatefulWidget {
  final SharedPreferences store;
  final List<ComposerTab> tabs;
  final Widget Function(TabController controller) builder;

  const _RememberedTabs({
    required this.store,
    super.key,
    required this.tabs,
    required this.builder,
  });

  static const storeKey = 'com.deltastone.emoji_picker_tab_name';

  /// Früher die Nummer des Tabs in der Folge Emojis, Sticker, GIFs.
  static const legacyStoreKey = 'com.deltastone.emoji_picker_tab';

  @override
  State<_RememberedTabs> createState() => _RememberedTabsState();
}

class _RememberedTabsState extends State<_RememberedTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TabController(
      length: widget.tabs.length,
      initialIndex: initialComposerTabIndex(
        widget.tabs,
        savedName: widget.store.getString(_RememberedTabs.storeKey),
        legacyIndex: widget.store.getInt(_RememberedTabs.legacyStoreKey),
      ),
      vsync: this,
    )..addListener(_save);
  }

  void _save() {
    if (_controller.indexIsChanging) return;
    widget.store.setString(
      _RememberedTabs.storeKey,
      widget.tabs[_controller.index].name,
    );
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

  /// Messenger (Eingabe): öffnet oder schließt die Sendeoptionen als
  /// Fenster über der Eingabe ([SendOptionsPanel]); [optionsOpen] sagt, ob
  /// es gerade offen ist.
  final VoidCallback? onToggleOptions;
  final bool optionsOpen;

  const ComposerSendButton({
    required this.canSend,
    required this.onSend,
    required this.offerVoice,
    required this.recording,
    required this.room,
    this.onSchedule,
    this.deleteOnRead = false,
    this.onDeleteOnReadChanged,
    this.onToggleOptions,
    this.optionsOpen = false,
    super.key,
  });

  bool get _hasOptions =>
      canSend &&
      onToggleOptions != null &&
      (onSchedule != null || onDeleteOnReadChanged != null);

  /// Messenger (Bewegung): Mikrofon, Senden und die Pille mit Sendeoptionen
  /// gehen mit Blenden und Skalieren ineinander über.
  @override
  Widget build(BuildContext context) {
    final (kind, button) = _button(context);
    return MotionSwitcher(
      scale: 0.6,
      child: KeyedSubtree(key: ValueKey(kind), child: button),
    );
  }

  (String, Widget) _button(BuildContext context) {
    final theme = Theme.of(context);
    final activeStyle = IconButton.styleFrom(
      backgroundColor: theme.bubbleColor,
      foregroundColor: theme.onBubbleColor,
    );
    if (offerVoice && PlatformInfos.platformCanRecord && !canSend) {
      if (recording.isRecording) {
        return (
          'recording',
          IconButton(
            tooltip: L10n.of(context).voiceMessage,
            onPressed: null,
            icon: const Icon(Icons.mic),
          ),
        );
      }
      return (
        'voice',
        HoverBuilder(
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
            icon: MotionSwitcher(
              scale: 0.85,
              child: Icon(
                hovered ? Icons.mic : Icons.mic_none_outlined,
                key: ValueKey(hovered),
              ),
            ),
          ),
        ),
      );
    }
    final flame = canSend && deleteOnRead;
    final send = IconButton(
      key: const Key('person_chat_send_button'),
      icon: Badge(
        isLabelVisible: flame,
        backgroundColor: theme.colorScheme.error,
        label: Icon(
          Icons.local_fire_department,
          size: 10,
          color: theme.colorScheme.onError,
        ),
        child: const Icon(Icons.send_outlined),
      ),
      tooltip: flame
          ? L10n.of(context).personChatSendDeletedAfterReading
          : L10n.of(context).send,
      onPressed: canSend ? onSend : null,
      style: canSend ? activeStyle : null,
    );
    if (!_hasOptions) return ('send', send);
    // Wie bei Signal: eine Pille aus Senden und Chevron, durch einen feinen
    // Strich getrennt.
    final fg = theme.onBubbleColor;
    return (
      'options',
      Material(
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
                    ? L10n.of(context).personChatSendDeletedAfterReading
                    : L10n.of(context).send,
                child: InkWell(
                  key: const Key('person_chat_send_button'),
                  onTap: onSend,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 8),
                    child: Badge(
                      isLabelVisible: flame,
                      backgroundColor: theme.colorScheme.error,
                      label: Icon(
                        Icons.local_fire_department,
                        size: 10,
                        color: theme.colorScheme.onError,
                      ),
                      child: Icon(Icons.send_outlined, color: fg, size: 22),
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 22, color: fg.withAlpha(70)),
              Tooltip(
                message: L10n.of(context).personChatSendOptions,
                child: InkWell(
                  key: const Key('person_chat_send_options'),
                  onTap: onToggleOptions,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4, right: 8),
                    // Wie die Kanalwahl: ▾ zu, ▴ offen, gedreht.
                    child: AnimatedRotation(
                      turns: optionsOpen ? 0.5 : 0,
                      duration: Motion.of(context, Motion.fast),
                      curve: Motion.curve,
                      child: Icon(Icons.expand_more, color: fg, size: 20),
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

/// Messenger (Eingabe): die Sendeoptionen (Nach dem Lesen löschen, Später
/// senden) als Fenster über der Eingabe, wie Anhängen und Kanalwahl.
class SendOptionsPanel extends StatelessWidget {
  final bool deleteOnRead;

  /// `null`, wo es nicht geht (Mail, Bearbeiten); das Fenster bleibt dabei
  /// offen.
  final ValueChanged<bool>? onDeleteOnReadChanged;

  /// `null`, wo nichts geplant werden kann.
  final ValueChanged<DateTime>? onSchedule;

  /// „Später senden …“: eigene Zeit wählen.
  final VoidCallback? onPickTime;

  /// Nur für Tests; sonst jetzt.
  final DateTime? now;

  const SendOptionsPanel({
    required this.deleteOnRead,
    this.onDeleteOnReadChanged,
    this.onSchedule,
    this.onPickTime,
    this.now,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final time = now ?? DateTime.now();
    final onDeleteOnReadChanged = this.onDeleteOnReadChanged;
    final onSchedule = this.onSchedule;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            l10n.personChatSendOptions,
            style: theme.textTheme.titleSmall,
          ),
        ),
        if (onDeleteOnReadChanged != null)
          SwitchListTile(
            value: deleteOnRead,
            onChanged: onDeleteOnReadChanged,
            secondary: Icon(
              deleteOnRead
                  ? Icons.local_fire_department
                  : Icons.local_fire_department_outlined,
              color: deleteOnRead ? theme.colorScheme.error : null,
            ),
            title: Text(l10n.deleteOnReadToggle),
          ),
        if (onDeleteOnReadChanged != null && onSchedule != null)
          const Divider(height: 8),
        if (onSchedule != null) ...[
          for (final preset in schedulePresets(time))
            ListTile(
              leading: const Icon(Icons.schedule_outlined),
              title: Text(preset.label(l10n)),
              // „In einer Stunde“ nennt die Uhrzeit nicht selbst.
              trailing: preset.labelNamesTime
                  ? null
                  : Text(
                      formatScheduleTime(
                        l10n,
                        preset.sendAt,
                        time,
                        omitToday: true,
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
              onTap: () => onSchedule(preset.sendAt),
            ),
          ListTile(
            leading: const Icon(Icons.edit_calendar_outlined),
            title: Text(l10n.scheduledSendLaterEllipsis),
            onTap: onPickTime,
          ),
        ],
      ],
    );
  }
}
