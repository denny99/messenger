import 'dart:async';

import 'package:collection/collection.dart';
import 'package:cross_file/cross_file.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/pages/chat/send_file_dialog.dart';
import 'package:fluffychat/utils/date_time_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';

import 'person_chat_list_item.dart';
import 'person_chats.dart';

/// Ein Verlauf für alle Einzelchats einer Person, wie Beepers zusammengeführte
/// Chats: WhatsApp, Signal, Discord … in einer Zeitleiste, darunter ein
/// Eingabefeld mit Kanal-Knopf, der bestimmt, über welches Netz die Antwort
/// geht.
///
/// Je Raum läuft eine eigene [Timeline]; die Seite mischt deren sichtbare
/// Nachrichten nach Zeit. Alles, was das schlanke Eingabefeld nicht kann
/// (Dateien, Sprachnachrichten, Bearbeiten), geht über den Einzelchat.
class PersonChatPage extends StatefulWidget {
  final String personKey;

  const PersonChatPage({required this.personKey, super.key});

  @override
  State<PersonChatPage> createState() => _PersonChatPageState();
}

/// Eine Nachricht im gemischten Verlauf mit der Zeitleiste ihres Raums, die
/// Message für Reaktionen, Bearbeitungen und Antworten braucht.
class _Item {
  final Event event;
  final Timeline timeline;

  const _Item(this.event, this.timeline);
}

/// Nur echte Nachrichten; Statusereignisse (Beitritte, Namensänderungen der
/// Bridge-Ghosts …) wären bei mehreren Räumen nur Rauschen.
const _shownTypes = {
  EventTypes.Message,
  EventTypes.Sticker,
  PollEventContent.startType,
};

const _historyCount = 30;

final Set<String> _bigEmojis = defaultEmojiSet.fold(
  <String>{},
  (emojis, category) => {...emojis, ...category.emoji.map((e) => e.emoji)},
);

class _PersonChatPageState extends State<PersonChatPage>
    with WidgetsBindingObserver {
  late final Client _client;
  late final PersonChats _personChats;
  PersonChat? _chat;
  final _timelines = <String, Timeline>{};
  final _loading = <String>{};
  List<_Item> _items = const [];
  bool _hasMoreHistory = false;
  bool _loadingHistory = false;

  /// Gesetzt, wenn ein Nachladen nichts brachte (Fehler, Server leer); dann
  /// lädt die Seite nicht mehr von selbst nach, sondern erst auf Knopfdruck.
  bool _historyStalled = false;

  String? _channelRoomId;
  bool _channelPicked = false;
  Event? _replyTo;
  Event? _selected;
  final _readMarkerSent = <String, String>{};
  final _input = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  bool _scrolledUp = false;

  @override
  void initState() {
    super.initState();
    _client = Matrix.of(context).client;
    WidgetsBinding.instance.addObserver(this);
    _personChats = PersonChats.of(_client);
    _personChats.index.addListener(_onIndex);
    _scroll.addListener(_onScroll);
    _applyIndex();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _personChats.index.removeListener(_onIndex);
    for (final timeline in _timelines.values) {
      timeline.cancelSubscriptions();
    }
    _timelines.clear();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _setReadMarkers();
  }

  void _onIndex() {
    if (mounted) setState(_applyIndex);
  }

  /// Übernimmt die Person aus dem Index und hält die Zeitleisten passend zu
  /// ihren Räumen; der Index wird bei jedem Sync neu gebaut.
  void _applyIndex() {
    final chat = _personChats.index.value.byKey[widget.personKey];
    if (chat == null) return;
    _chat = chat;
    final roomIds = chat.chats.map((c) => c.room.id).toSet();
    for (final roomId in _timelines.keys.toList()) {
      if (!roomIds.contains(roomId)) {
        _timelines.remove(roomId)?.cancelSubscriptions();
      }
    }
    for (final c in chat.chats) {
      if (!_timelines.containsKey(c.room.id) && _loading.add(c.room.id)) {
        _loadTimeline(c.room);
      }
    }
    _merge();
    _pickDefaultChannel();
  }

  Future<void> _loadTimeline(Room room) async {
    final Timeline timeline;
    try {
      timeline = await room.getTimeline(onUpdate: () => _onUpdate(room.id));
    } catch (e, s) {
      Logs().w('Zeitleiste für ${room.id} nicht geladen', e, s);
      _loading.remove(room.id);
      return;
    }
    _loading.remove(room.id);
    if (!mounted || _chat?.chatOf(room.id) == null) {
      timeline.cancelSubscriptions();
      return;
    }
    _timelines[room.id] = timeline;
    timeline.requestKeys(onlineKeyBackupOnly: false);
    // Ein Raum ohne gespeicherte Nachrichten lädt gleich nach, sonst stünde
    // er im gemischten Verlauf leer da.
    if (timeline.events.isEmpty && timeline.canRequestHistory) {
      unawaited(timeline.requestHistory(historyCount: _historyCount));
    }
    if (room.markedUnread) unawaited(room.markUnread(false));
    setState(() {
      _historyStalled = false;
      _merge();
      _pickDefaultChannel();
    });
    _setReadMarkers();
  }

  void _onUpdate(String roomId) {
    if (!mounted || !_timelines.containsKey(roomId)) return;
    setState(() {
      _merge();
      _pickDefaultChannel();
    });
    _setReadMarkers();
  }

  /// Die Grenze, bis zu der alle Räume geladen sind: die jüngste unter den
  /// ältesten geladenen Nachrichten der Räume, die noch Verlauf haben. Ältere
  /// Nachrichten bleiben verborgen, bis die übrigen Räume so weit nachgeladen
  /// haben; so landet Nachgeladenes immer oben und nie mitten im Verlauf.
  DateTime? _historyCutoff() {
    DateTime? cutoff;
    for (final timeline in _timelines.values) {
      if (!timeline.canRequestHistory || timeline.events.isEmpty) continue;
      final oldest = timeline.events.last.originServerTs;
      if (cutoff == null || oldest.isAfter(cutoff)) cutoff = oldest;
    }
    return cutoff;
  }

  void _merge() {
    final cutoff = _historyCutoff();
    final items = <_Item>[];
    for (final timeline in _timelines.values) {
      for (final event in timeline.events.filterByVisibleInGui()) {
        if (!_shownTypes.contains(event.type)) continue;
        if (cutoff != null && event.originServerTs.isBefore(cutoff)) continue;
        items.add(_Item(event, timeline));
      }
    }
    // Stabil sortieren, damit gleich alte Nachrichten eines Raums in ihrer
    // Reihenfolge bleiben.
    mergeSort(
      items,
      compare: (a, b) =>
          b.event.originServerTs.compareTo(a.event.originServerTs),
    );
    _items = items;
    _hasMoreHistory = _timelines.values.any((t) => t.canRequestHistory);
  }

  int get _eventCount =>
      _timelines.values.fold(0, (sum, t) => sum + t.events.length);

  Future<void> _requestHistory({bool force = false}) async {
    if (_loadingHistory || (_historyStalled && !force)) return;
    final cutoff = _historyCutoff();
    final timelines = _timelines.values
        .where(
          (t) =>
              t.canRequestHistory &&
              !t.isRequestingHistory &&
              (t.events.isEmpty ||
                  cutoff == null ||
                  !t.events.last.originServerTs.isBefore(cutoff)),
        )
        .toList();
    if (timelines.isEmpty) return;
    final before = _eventCount;
    setState(() => _loadingHistory = true);
    try {
      await Future.wait(
        timelines.map((t) => t.requestHistory(historyCount: _historyCount)),
      );
    } catch (e, s) {
      Logs().w('Verlauf nicht nachgeladen', e, s);
    }
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      _historyStalled = _eventCount == before;
      _merge();
    });
  }

  void _onScroll() {
    final scrolledUp = _scroll.hasClients && _scroll.position.pixels > 64;
    if (scrolledUp == _scrolledUp) return;
    _scrolledUp = scrolledUp;
    if (!scrolledUp) _setReadMarkers();
  }

  /// Markiert jeden Raum mit neuen Nachrichten als gelesen, solange die Seite
  /// sichtbar ist und unten steht, wie der normale Chat.
  void _setReadMarkers() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (_scrolledUp) return;
    for (final timeline in _timelines.values) {
      final room = timeline.room;
      if (!room.hasNewMessages && room.notificationCount == 0) continue;
      final eventId = timeline.events
          .firstWhereOrNull((e) => e.status.isSynced)
          ?.eventId;
      if (eventId == null || _readMarkerSent[room.id] == eventId) continue;
      _readMarkerSent[room.id] = eventId;
      timeline
          .setReadMarker(
            eventId: eventId,
            public: AppSettings.sendPublicReadReceipts.value,
          )
          .catchError((Object e, StackTrace s) {
            Logs().w('Lesemarke für ${room.id} nicht gesetzt', e, s);
            if (_readMarkerSent[room.id] == eventId) {
              _readMarkerSent.remove(room.id);
            }
          });
    }
  }

  ContactChat? get _channel {
    final roomId = _channelRoomId;
    return roomId == null ? null : _chat?.chatOf(roomId);
  }

  /// Standard-Kanal: der Raum der neuesten eingehenden Nachricht, sonst der
  /// mit der neuesten Aktivität. Folgt neuen Nachrichten, bis man selbst einen
  /// Kanal wählt, aber nie mitten im Tippen.
  void _pickDefaultChannel() {
    final chat = _chat;
    if (chat == null) return;
    if (_channel != null && (_channelPicked || _input.text.isNotEmpty)) return;
    final me = _client.userID;
    var roomId = _items
        .firstWhereOrNull((i) => i.event.senderId != me)
        ?.timeline
        .room
        .id;
    roomId ??= chat.rooms
        .where((r) => r.lastEvent != null && r.lastEvent!.senderId != me)
        .sorted(
          (a, b) => b.lastEvent!.originServerTs.compareTo(
            a.lastEvent!.originServerTs,
          ),
        )
        .firstOrNull
        ?.id;
    _channelRoomId = roomId ?? chat.newestChat.room.id;
  }

  void _selectChannel(String roomId) {
    setState(() {
      _channelRoomId = roomId;
      _channelPicked = true;
      if (_replyTo != null && _replyTo!.room.id != roomId) _replyTo = null;
    });
    _focus.requestFocus();
  }

  /// Antworten geht nur im Raum der Nachricht: der Kanal wechselt dorthin.
  void _reply(Event event) {
    setState(() {
      _replyTo = event;
      _selected = null;
      _channelRoomId = event.room.id;
      _channelPicked = true;
    });
    _focus.requestFocus();
  }

  void _send() {
    final text = _input.text.trim();
    final room = _channel?.room;
    if (text.isEmpty || room == null) return;
    unawaited(
      room.sendTextEvent(text, inReplyTo: _replyTo).catchError((
        Object e,
        StackTrace s,
      ) {
        Logs().w('Nachricht nicht gesendet', e, s);
        return null;
      }),
    );
    setState(() {
      _input.clear();
      _replyTo = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey.keyLabel == 'Enter' &&
        !HardwareKeyboard.instance.isShiftPressed &&
        AppSettings.sendOnEnter.value) {
      if (event is KeyDownEvent) _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _openRoom(String roomId, {String? eventId}) => context.go(
    eventId == null ? '/rooms/$roomId' : '/rooms/$roomId?event=$eventId',
  );

  void _onSelect(Event event) => setState(
    () => _selected = _selected?.eventId == event.eventId ? null : event,
  );

  Future<void> _copy(Event event) async {
    await Clipboard.setData(
      ClipboardData(
        text: event
            .getDisplayEvent(_timelines[event.room.id]!)
            .calcLocalizedBody(
              MatrixLocals(L10n.of(context)),
              hideReply: true,
              plaintextBody: true,
              removeMarkdown: true,
            ),
      ),
    );
    if (mounted) setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    if (chat == null) {
      return Scaffold(
        appBar: AppBar(
          leading: FluffyThemes.isColumnMode(context)
              ? null
              : BackButton(onPressed: () => context.go('/rooms')),
        ),
        body: Center(
          child: _personChats.index.value.ready
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Diese Person hat keine zusammengeführten Chats mehr.',
                    textAlign: TextAlign.center,
                  ),
                )
              : const CircularProgressIndicator.adaptive(),
        ),
      );
    }
    final selected = _selected;
    return Scaffold(
      appBar: selected != null
          ? _selectionAppBar(context, selected)
          : _appBar(context, chat),
      body: Column(
        children: [
          Expanded(child: _timeline(context, chat)),
          _composer(context, chat),
        ],
      ),
    );
  }

  PreferredSizeWidget _appBar(BuildContext context, PersonChat chat) => AppBar(
    automaticallyImplyLeading: false,
    leading: FluffyThemes.isColumnMode(context)
        ? null
        : BackButton(onPressed: () => context.go('/rooms')),
    titleSpacing: FluffyThemes.isColumnMode(context) ? 24 : 0,
    title: Row(
      children: [
        PersonAvatar(chat.person, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(chat.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Row(
                children: [
                  for (final network in chat.networks)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: NetworkLogo(network, size: 14),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
    actions: [
      PopupMenuButton<String>(
        icon: const Icon(Icons.open_in_new_outlined),
        tooltip: 'Einzelchat öffnen',
        onSelected: _openRoom,
        itemBuilder: (context) => [
          for (final c in chat.chats)
            PopupMenuItem(value: c.room.id, child: PersonRoomTile(c)),
        ],
      ),
    ],
  );

  PreferredSizeWidget _selectionAppBar(BuildContext context, Event event) {
    final theme = Theme.of(context);
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: theme.colorScheme.tertiaryContainer,
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: L10n.of(context).close,
        onPressed: () => setState(() => _selected = null),
      ),
      actions: [
        if (event.room.canSendDefaultMessages && event.status.isSynced)
          IconButton(
            icon: const Icon(Icons.reply_outlined),
            tooltip: 'Antworten',
            onPressed: () => _reply(event),
          ),
        IconButton(
          icon: const Icon(Icons.copy_outlined),
          tooltip: 'Kopieren',
          onPressed: () => _copy(event),
        ),
        IconButton(
          icon: const Icon(Icons.open_in_new_outlined),
          tooltip: 'Im Einzelchat öffnen',
          onPressed: () => _openRoom(
            event.room.id,
            eventId: event.status.isSynced ? event.eventId : null,
          ),
        ),
      ],
    );
  }

  Widget _timeline(BuildContext context, PersonChat chat) {
    final theme = Theme.of(context);
    final colors = [theme.secondaryBubbleColor, theme.bubbleColor];
    final horizontalPadding = FluffyThemes.isColumnMode(context) ? 8.0 : 0.0;
    final networks = {for (final c in chat.chats) c.room.id: c.network};
    final items = _items;
    return SelectionArea(
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(AppSettings.fontSizeFactor.value),
        ),
        child: ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: EdgeInsets.symmetric(
            vertical: 8,
            horizontal: horizontalPadding,
          ),
          keyboardDismissBehavior: PlatformInfos.isIOS
              ? ScrollViewKeyboardDismissBehavior.onDrag
              : ScrollViewKeyboardDismissBehavior.manual,
          itemCount: items.length + 1,
          itemBuilder: (context, i) {
            if (i == items.length) return _historyFooter(context);
            final item = items[i];
            final event = item.event;
            final older = i + 1 < items.length ? items[i + 1] : null;
            final newer = i > 0 ? items[i - 1] : null;
            final network = networks[event.room.id];
            final displayDate =
                older == null ||
                !event.originServerTs.sameDay(older.event.originServerTs);
            return Column(
              key: ValueKey(event.transactionId ?? event.eventId),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (displayDate) _DateChip(event.originServerTs),
                Message(
                  event,
                  // Nachbarn nur aus demselben Raum: so beginnt bei jedem
                  // Wechsel des Netzes ein neuer Block mit Uhrzeit und Logo.
                  nextEvent: older?.timeline == item.timeline
                      ? older!.event
                      : null,
                  previousEvent: newer?.timeline == item.timeline
                      ? newer!.event
                      : null,
                  bigEmojis: _bigEmojis,
                  onSwipe: () => _reply(event),
                  onInfoTab: (_) {},
                  onMention: () {},
                  onEdit: () {},
                  onSelect: _onSelect,
                  scrollToEventId: (_) {},
                  selected: _selected?.eventId == event.eventId,
                  singleSelected: _selected?.eventId == event.eventId,
                  timeline: item.timeline,
                  scrollController: _scroll,
                  colors: colors,
                  enterThread: null,
                  networkBadge: network == null
                      ? null
                      : NetworkLogo(network, size: 13),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _historyFooter(BuildContext context) {
    if (!_hasMoreHistory) return const SizedBox(height: 8);
    if (!_loadingHistory && !_historyStalled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _requestHistory();
      });
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: _loadingHistory
            ? const CircularProgressIndicator.adaptive(strokeWidth: 2)
            : TextButton.icon(
                onPressed: () => _requestHistory(force: true),
                icon: const Icon(Icons.arrow_upward_outlined),
                label: const Text('Ältere Nachrichten laden'),
              ),
      ),
    );
  }

  /// Höhe der Knöpfe neben dem Eingabefeld, damit Kanal-Logo, ⊕ und Senden
  /// auf einer Linie sitzen.
  static const double _controlHeight = 48;

  /// Einfügen wie im normalen Chat: Dateien oder ein Bild aus der
  /// Zwischenablage gehen über den Datei-Dialog in den gewählten Kanal, sonst
  /// wird Text eingefügt.
  Future<void> _pasteFromClipboard(Room room) async {
    final files = await Pasteboard.files();
    if (files.isNotEmpty) {
      await _sendFiles(room, files.map(XFile.new).toList());
      return;
    }
    final image = await Pasteboard.image;
    if (image != null) {
      await _sendFiles(room, [XFile.fromData(image)]);
      return;
    }
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || text.isEmpty) return;
    final value = _input.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    _input.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, text),
      selection: TextSelection.collapsed(offset: selection.start + text.length),
    );
    setState(() {});
  }

  Future<void> _sendFiles(Room room, List<XFile> files) async {
    if (!mounted || files.isEmpty) return;
    await showAdaptiveDialog(
      context: context,
      builder: (c) => SendFileDialog(
        files: files,
        room: room,
        outerContext: context,
        threadRootEventId: null,
        threadLastEventId: null,
      ),
    );
  }

  Widget _composer(BuildContext context, PersonChat chat) {
    final theme = Theme.of(context);
    final channel = _channel ?? chat.newestChat;
    final replyTo = _replyTo;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FluffyThemes.maxTimelineWidth,
            ),
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              clipBehavior: Clip.hardEdge,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (replyTo != null) _replyBar(context, replyTo),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      PopupMenuButton<String>(
                        tooltip: 'Kanal wählen',
                        onSelected: _selectChannel,
                        itemBuilder: (context) => [
                          for (final c in chat.chats)
                            PopupMenuItem(
                              value: c.room.id,
                              child: PersonRoomTile(
                                c,
                                selected: c.room.id == channel.room.id,
                              ),
                            ),
                        ],
                        child: SizedBox(
                          height: _controlHeight,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12, right: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                NetworkLogo(channel.network, size: 24),
                                const Icon(Icons.arrow_drop_down, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: _controlHeight,
                        child: Center(
                          child: IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            tooltip:
                                'Im Einzelchat öffnen (Dateien, Sprachnachricht …)',
                            onPressed: () => _openRoom(channel.room.id),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Actions(
                            actions: kIsWeb
                                ? {}
                                : <Type, Action<Intent>>{
                                    PasteTextIntent:
                                        CallbackAction<PasteTextIntent>(
                                          onInvoke: (_) =>
                                              _pasteFromClipboard(channel.room),
                                        ),
                                  },
                            child: TextField(
                              contentInsertionConfiguration:
                                  ContentInsertionConfiguration(
                                    onContentInserted: (content) {
                                      final data = content.data;
                                      if (data == null) return;
                                      _sendFiles(channel.room, [
                                        XFile.fromData(
                                          data,
                                          mimeType: content.mimeType,
                                          name: content.uri.split('/').last,
                                        ),
                                      ]);
                                    },
                                  ),
                              controller: _input,
                              focusNode: _focus,
                              autofocus: !PlatformInfos.isMobile,
                              minLines: 1,
                              maxLines: 8,
                              keyboardType: TextInputType.multiline,
                              textInputAction:
                                  AppSettings.sendOnEnter.value &&
                                      PlatformInfos.isMobile
                                  ? TextInputAction.send
                                  : null,
                              onSubmitted: (_) => _send(),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText:
                                    'Nachricht über ${channel.network.label}',
                                hintMaxLines: 1,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: _controlHeight,
                        child: Center(
                          child: IconButton(
                            icon: const Icon(Icons.send_outlined),
                            tooltip: 'Senden',
                            onPressed: _input.text.trim().isEmpty
                                ? null
                                : _send,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _replyBar(BuildContext context, Event event) {
    final theme = Theme.of(context);
    final network = _chat?.chatOf(event.room.id)?.network;
    final timeline = _timelines[event.room.id];
    final body = (timeline == null ? event : event.getDisplayEvent(timeline))
        .calcLocalizedBody(
          MatrixLocals(L10n.of(context)),
          hideReply: true,
          plaintextBody: true,
          removeMarkdown: true,
        );
    final sender = event.senderId == _client.userID
        ? L10n.of(context).you
        : event.senderFromMemoryOrFallback.calcDisplayname();
    return Container(
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Row(
        children: [
          if (network != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: NetworkLogo(network, size: 14),
            ),
          Expanded(
            child: Text(
              'Antwort an $sender: $body',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: L10n.of(context).close,
            onPressed: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }
}

/// Datumstrenner wie im normalen Chat.
class _DateChip extends StatelessWidget {
  final DateTime date;

  const _DateChip(this.date);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 16.0),
      child: Center(
        child: Material(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius * 2),
          color: theme.colorScheme.inverseSurface.withAlpha(200),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
            child: Text(
              date.localizedDate(context),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onInverseSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
