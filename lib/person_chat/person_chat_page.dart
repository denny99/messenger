import 'dart:async';

import 'package:collection/collection.dart';
import 'package:cross_file/cross_file.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:emoji_picker_flutter/locales/default_emoji_set_locale.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/contacts/network_reach.dart';
import 'package:fluffychat/contacts/write_email.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/confirm_delete.dart';
import 'package:fluffychat/networks/person_status.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/pages/chat/attachments/attachment_tray.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:fluffychat/pages/chat/attachments/send_attachments.dart';
import 'package:fluffychat/pages/chat/chat_input_row.dart';
import 'package:fluffychat/pages/chat/events/message.dart';
import 'package:fluffychat/pages/chat/input_bar.dart';
import 'package:fluffychat/pages/chat/trust_user_key_dialog.dart';
import 'package:fluffychat/utils/date_time_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/chat_settings_popup_menu.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:url_launcher/url_launcher.dart';

import 'person_chat_list_item.dart';
import 'person_chats.dart';
import 'room_state.dart';
import 'room_state_widgets.dart';

/// Ein Verlauf für alle Einzelchats einer Person, wie Beepers zusammengeführte
/// Chats: WhatsApp, Signal, Discord … in einer Zeitleiste, darunter ein
/// Eingabefeld mit Kanal-Knopf, der bestimmt, über welches Netz die Antwort
/// geht.
///
/// Je Raum läuft eine eigene [Timeline]; die Seite mischt deren sichtbare
/// Nachrichten nach Zeit. Dateien gehen wie im normalen Chat über die
/// Anhangsleiste über dem Eingabefeld; was das Eingabefeld nicht kann
/// (Sprachnachrichten, Bearbeiten), geht über den Einzelchat.
class PersonChatPage extends StatefulWidget {
  final String personKey;

  /// Raum, der als Kanal vorgewählt wird (`?room=`, etwa nach der Umleitung
  /// von `/rooms/<id>`).
  final String? roomId;

  /// Ereignis, zu dem gesprungen werden soll (`?event=`). Vorerst wählt es nur
  /// seinen Raum als Kanal; der Sprung selbst kommt später.
  final String? eventId;

  /// Text für das Eingabefeld (`?body=`).
  final String? body;

  /// Messenger (Raum): `?action=call` (aus Anruf-Benachrichtigungen) startet
  /// den Anruf im Raum [roomId] oder tritt ihm bei.
  final String? action;

  /// Messenger (Raum): ein verlassener Raum aus dem Archiv
  /// (`/rooms/archive/<id>`, siehe ArchivedRoomChatPage); nur lesbar.
  final ArchivedRoom? archived;

  const PersonChatPage({
    required this.personKey,
    this.roomId,
    this.eventId,
    this.body,
    this.action,
    this.archived,
    super.key,
  });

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

  /// Der eben angelegte Mail-Chat, bis der Index ihn der Person zuordnet;
  /// dann wird er der Kanal. Solange geht nichts raus.
  String? _pendingEmailRoomId;
  Timer? _pendingEmailTimer;
  Event? _replyTo;

  /// Die eigene Nachricht, die gerade bearbeitet wird; Senden ersetzt sie.
  Event? _editing;
  Event? _selected;

  /// Anhänge, die mit dem nächsten Senden in den gewählten Kanal gehen; ein
  /// Kanalwechsel nimmt sie mit.
  final List<XFile> _attachments = [];
  bool _dragging = false;
  final _readMarkerSent = <String, String>{};
  final _input = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  final _scroll = ScrollController();
  bool _scrolledUp = false;

  /// Messenger (Raum): der offene Thread; der Verlauf zeigt dann nur ihn und
  /// Senden geht in ihn.
  PersonChatThread? _thread;

  /// Messenger (Raum): der Raum, dessen Details die dritte Spalte zeigt
  /// (sonst der Kanal).
  String? _detailsRoomId;

  void _enterThread(Room room, String rootEventId) => setState(() {
    _thread = PersonChatThread(room.id, rootEventId);
    _selected = null;
    _channelRoomId = room.id;
    _channelPicked = true;
    _merge();
  });

  void _closeThread() => setState(() {
    _thread = null;
    _selected = null;
    _merge();
  });

  /// Messenger (Raum): die Details in der dritten Spalte, falls breit genug
  /// und eingeschaltet.
  Room? get _detailsColumnRoom => detailsColumnRoom(
    shown:
        FluffyThemes.isThreeColumnMode(context) &&
        AppSettings.displayChatDetailsColumn.value,
    chosen: _detailsRoomId == null
        ? null
        : _chat?.chatOf(_detailsRoomId!)?.room,
    channel: _channel?.room,
  );

  /// Messenger (Raum): Details von [room] als dritte Spalte zeigen, oder
  /// ausblenden, wenn sie schon offen sind.
  Future<void> _toggleDetailsColumn(Room? room) async {
    final current = _detailsColumnRoom;
    final hide = current != null && (room == null || current.id == room.id);
    setState(() => _detailsRoomId = hide ? null : room?.id);
    await AppSettings.displayChatDetailsColumn.setItem(!hide);
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _client = Matrix.of(context).client;
    WidgetsBinding.instance.addObserver(this);
    _personChats = PersonChats.of(_client);
    _personChats.index.addListener(_onIndex);
    _scroll.addListener(_onScroll);
    final roomId = widget.roomId;
    if (roomId != null) {
      _channelRoomId = roomId;
      _channelPicked = true;
    }
    _applyIndex();
    _loadDraft();
    _applyShare();
    _input.addListener(_onInputChanged);
    // Messenger (Raum): Anruf aus der Benachrichtigung.
    startCallForAction(context, widget.action, widget.roomId);
  }

  /// Messenger: `?body=` und was beim Teilen/Weiterleiten mitkam
  /// ([PendingShare], von der Umleitung `/rooms/<id>` abgelegt): Text ins
  /// Eingabefeld, Dateien in die Anhangsleiste, weitergeleitete Nachrichten
  /// gehen wie im Einzelchat gleich in den Raum.
  void _applyShare() {
    final texts = <String>[];
    final body = widget.body;
    if (body != null && body.isNotEmpty) texts.add(body);
    final roomId = widget.roomId;
    final items = roomId == null ? null : PendingShare.take(roomId);
    if (items != null) {
      final room = _client.getRoomById(roomId!);
      for (final item in items) {
        if (item is TextShareItem) texts.add(item.value);
        if (item is FileShareItem) _attachments.add(item.value);
        if (item is ContentShareItem && room != null) {
          unawaited(
            room.sendEvent(item.value.copy()).catchError((Object e) {
              Logs().w('Weitergeleitete Nachricht nicht gesendet', e);
              return null;
            }),
          );
        }
      }
    }
    if (texts.isNotEmpty) _input.text = texts.join('\n');
  }

  /// Messenger: Entwurf je Person auf diesem Gerät, wie `draft_<roomId>` im
  /// einzelnen Chat (lib/pages/chat/chat.dart). Beim Bearbeiten einer
  /// gesendeten Nachricht wird nichts gemerkt.
  String get _draftKey => 'draft_person_${widget.personKey}';
  Timer? _draftTimer;

  void _loadDraft() {
    final draft = Matrix.of(context).store.getString(_draftKey);
    if (draft != null && draft.isNotEmpty) _input.text = draft;
  }

  void _onInputChanged() {
    if (_editing != null) return;
    final text = _input.text;
    _draftTimer?.cancel();
    _draftTimer = Timer(
      const Duration(milliseconds: 500),
      () => _storeDraft(text),
    );
  }

  void _storeDraft(String text) {
    final store = Matrix.of(context).store;
    if (text.trim().isEmpty) {
      store.remove(_draftKey);
    } else {
      store.setString(_draftKey, text);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _personChats.index.removeListener(_onIndex);
    OpenPersonChat.clear(this);
    for (final timeline in _timelines.values) {
      timeline.cancelSubscriptions();
    }
    _timelines.clear();
    _pendingEmailTimer?.cancel();
    if (_draftTimer?.isActive ?? false) {
      _draftTimer!.cancel();
      if (_editing == null) _storeDraft(_input.text);
    }
    _input.removeListener(_onInputChanged);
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
    // Messenger (Raum): ein archivierter Raum steht in keinem Index.
    final archived = widget.archived;
    final chat = archived != null
        ? (_chat ?? PersonChat.ofRoom(archived.room))
        : _personChats.index.value.find(widget.personKey, client: _client);
    if (chat == null) return;
    _chat = chat;
    final roomIds = chat.chats.map((c) => c.room.id).toSet();
    for (final roomId in _timelines.keys.toList()) {
      if (!roomIds.contains(roomId)) {
        _timelines.remove(roomId)?.cancelSubscriptions();
      }
    }
    for (final c in chat.chats) {
      // Messenger (Raum): Einladungen haben noch keinen Verlauf.
      if (c.room.membership == Membership.invite) continue;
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
      // Messenger (Raum): ein archivierter Raum bringt seine Zeitleiste mit.
      timeline = widget.archived?.room.id == room.id
          ? widget.archived!.timeline
          : await room.getTimeline(onUpdate: () => _onUpdate(room.id));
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

  /// Räume, deren Verlauf zu Ende ist, obwohl das SDK noch mehr verspricht:
  /// Nachladen brachte nichts (etwa ein neuer Mail-Chat, dessen Anfang vor
  /// dem eigenen Beitritt nicht sichtbar ist). Sie halten die Grenze nicht
  /// mehr fest, sonst blieben die Nachrichten der übrigen Räume verborgen.
  final _exhausted = <String>{};

  bool _canLoadMore(Timeline timeline) =>
      timeline.canRequestHistory && !_exhausted.contains(timeline.room.id);

  /// Die Grenze, bis zu der alle Räume geladen sind: die jüngste unter den
  /// ältesten geladenen Nachrichten der Räume, die noch Verlauf haben. Ältere
  /// Nachrichten bleiben verborgen, bis die übrigen Räume so weit nachgeladen
  /// haben; so landet Nachgeladenes immer oben und nie mitten im Verlauf.
  DateTime? _historyCutoff() {
    DateTime? cutoff;
    for (final timeline in _timelines.values) {
      if (!_canLoadMore(timeline) || timeline.events.isEmpty) continue;
      final oldest = timeline.events.last.originServerTs;
      if (cutoff == null || oldest.isAfter(cutoff)) cutoff = oldest;
    }
    return cutoff;
  }

  void _merge() {
    // Messenger (Raum): im Thread nur dessen Nachrichten, ohne Grenze.
    final thread = _thread;
    final cutoff = thread == null ? _historyCutoff() : null;
    final items = <_Item>[];
    for (final timeline in _timelines.values) {
      for (final event in personChatVisibleEvents(
        timeline.room.id,
        timeline.events,
        thread,
      )) {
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
    _hasMoreHistory = _timelines.values.any(_canLoadMore);
  }

  int get _eventCount =>
      _timelines.values.fold(0, (sum, t) => sum + t.events.length);

  Future<void> _requestHistory({bool force = false}) async {
    if (_loadingHistory || (_historyStalled && !force)) return;
    final cutoff = _historyCutoff();
    final timelines = _timelines.values
        .where(
          (t) =>
              _canLoadMore(t) &&
              !t.isRequestingHistory &&
              (t.events.isEmpty ||
                  cutoff == null ||
                  !t.events.last.originServerTs.isBefore(cutoff)),
        )
        .toList();
    if (timelines.isEmpty) return;
    final before = _eventCount;
    final counts = {for (final t in timelines) t: t.events.length};
    setState(() => _loadingHistory = true);
    var failed = false;
    try {
      await Future.wait(
        timelines.map((t) => t.requestHistory(historyCount: _historyCount)),
      );
    } catch (e, s) {
      failed = true;
      Logs().w('Verlauf nicht nachgeladen', e, s);
    }
    if (!mounted) return;
    var newlyExhausted = false;
    if (!failed) {
      counts.forEach((timeline, count) {
        if (timeline.events.length == count &&
            _exhausted.add(timeline.room.id)) {
          newlyExhausted = true;
        }
      });
    }
    setState(() {
      _loadingHistory = false;
      // Ist nur ein Raum zu Ende, rückt die Grenze weiter: kein Stillstand.
      _historyStalled = _eventCount == before && !newlyExhausted;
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
    final pending = _pendingEmailRoomId;
    if (pending != null) {
      if (chat.chatOf(pending) == null) return;
      _pendingEmailRoomId = null;
      _pendingEmailTimer?.cancel();
      _channelRoomId = pending;
      _channelPicked = true;
      return;
    }
    if (_channel != null &&
        (_channelPicked || _input.text.isNotEmpty || _attachments.isNotEmpty)) {
      return;
    }
    final me = _client.userID;
    var roomId = _items
        .firstWhereOrNull((i) => i.event.senderId != me)
        ?.timeline
        .room
        .id;
    roomId ??= chat.rooms
        .where(
          (r) =>
              r.lastEvent != null &&
              r.lastEvent!.senderId != me &&
              _isMessage(r.lastEvent!),
        )
        .sorted(
          (a, b) => b.lastEvent!.originServerTs.compareTo(
            a.lastEvent!.originServerTs,
          ),
        )
        .firstOrNull
        ?.id;
    _channelRoomId = roomId ?? chat.newestChat.room.id;
  }

  /// Nur Nachrichten der Person zählen, keine Änderungen der Bridge am Raum.
  static bool _isMessage(Event e) =>
      e.type == EventTypes.Message ||
      e.type == EventTypes.Encrypted ||
      e.type == EventTypes.Sticker;

  void _selectChannel(String roomId) {
    setState(() {
      _channelRoomId = roomId;
      _channelPicked = true;
      // Messenger (Raum): ein anderer Kanal verlässt den Thread.
      if (_thread != null && _thread!.roomId != roomId) {
        _thread = null;
        _merge();
      }
      if (_replyTo != null && _replyTo!.room.id != roomId) _replyTo = null;
      if (_editing != null && _editing!.room.id != roomId) {
        _editing = null;
        _input.clear();
      }
    });
    _focus.requestFocus();
  }

  static const _emailChoice = 'email:';
  static const _startChoice = 'start:';

  /// Netze, in denen es mit der Person noch keinen Chat gibt, er sich aber
  /// über die Bridge anlegen lässt: Steam-Freunde (zusammengeführt) und
  /// Nummern, die WhatsApp/Signal/Telegram bestätigt haben.
  List<({ChatNetwork network, String identifier, String label})> _startChoices(
    ContactPerson person,
  ) => [
    for (final c in person.pending)
      if (!person.networks.contains(c.network))
        (
          network: c.network,
          identifier: c.userId.localpart!.replaceFirst(
            '${c.network.name}_',
            '',
          ),
          label: c.name,
        ),
    for (final network in NetworkReach.phoneNetworks)
      if (!person.networks.contains(network))
        for (final digits in NetworkReach.phoneDigits(
          person,
        ).where((d) => NetworkReach.reach(network, d) == true).take(1))
          (network: network, identifier: '+$digits', label: '+$digits'),
  ];

  /// Auswahl im Kanal-Menü: ein Raum der Person oder `email:<Adresse>` für
  /// eine Adresse aus dem Adressbuch, zu der es noch keinen Mail-Chat gibt.
  void _onChannelChoice(String value) {
    if (value.startsWith(_emailChoice)) {
      _startEmail(value.substring(_emailChoice.length));
    } else if (value.startsWith(_startChoice)) {
      final rest = value.substring(_startChoice.length);
      final colon = rest.indexOf(':');
      final network = ChatNetwork.values.byName(rest.substring(0, colon));
      _startNetwork(network, rest.substring(colon + 1));
    } else {
      _selectChannel(value);
    }
  }

  /// Legt über die Bridge von [network] den Chat mit [identifier] an
  /// (`start-chat`) und schaltet wie bei einer neuen Mail auf ihn um.
  Future<void> _startNetwork(ChatNetwork network, String identifier) async {
    final result = await showFutureLoadingDialog<String>(
      context: context,
      future: () => startBridgeChat(_client, network, identifier),
    );
    final roomId = result.result;
    if (roomId == null || !mounted) return;
    _switchToNewRoom(roomId);
  }

  /// Legt über die Mail-Bridge den Mail-Chat an [address] an und schaltet auf
  /// ihn um, sobald er im Index bei der Person steht. Ordnet ihn der Index
  /// nicht zu, öffnet sich nach 20 Sekunden der Raum selbst.
  Future<void> _startEmail(String address) async {
    final roomId = await createEmailChat(context, address);
    if (roomId == null || !mounted) return;
    _switchToNewRoom(roomId);
  }

  void _switchToNewRoom(String roomId) {
    setState(() {
      _pendingEmailRoomId = roomId;
      _replyTo = null;
      _pickDefaultChannel();
    });
    _pendingEmailTimer?.cancel();
    if (_pendingEmailRoomId != null) {
      _pendingEmailTimer = Timer(const Duration(seconds: 20), () {
        if (!mounted || _pendingEmailRoomId != roomId) return;
        setState(() => _pendingEmailRoomId = null);
        // Messenger: nicht mehr in den Einzelchat, sondern in den Chat des
        // Raums (er gehört nicht zu dieser Person, sonst wäre er Kanal).
        context.go(personChatRouteOfRoom(_client, roomId));
      });
    }
    _focus.requestFocus();
  }

  /// Bearbeiten wie im normalen Chat: nur eigene, gesendete Textnachrichten.
  /// Die Bridge gibt die Änderung ans Netz weiter, soweit es das kann.
  bool _canEdit(Event event) =>
      event.senderId == _client.userID &&
      event.status.isSent &&
      !event.redacted &&
      event.type == EventTypes.Message &&
      event.messageType == MessageTypes.Text &&
      event.room.canSendDefaultMessages;

  void _startEdit(Event event) {
    final timeline = _timelines[event.room.id];
    setState(() {
      _editing = event;
      _replyTo = null;
      _selected = null;
      _channelRoomId = event.room.id;
      _channelPicked = true;
      _input.text = (timeline == null ? event : event.getDisplayEvent(timeline))
          .calcLocalizedBody(MatrixLocals(L10n.of(context)), hideReply: true);
    });
    _focus.requestFocus();
  }

  /// Löschen wie im normalen Chat: gesendete Nachrichten werden zurückgezogen
  /// (die Bridges löschen sie im Netz für alle, soweit es das erlaubt),
  /// ungesendete verworfen.
  Future<void> _delete(Event event) async {
    if (event.status.isSent) {
      if (!await confirmDeleteMessages(context, event.room) || !mounted) {
        return;
      }
      await showFutureLoadingDialog(
        context: context,
        future: () => event.redactEvent(),
      );
    } else {
      await event.cancelSend();
    }
    if (mounted) setState(() => _selected = null);
  }

  /// Antworten geht nur im Raum der Nachricht: der Kanal wechselt dorthin.
  void _reply(Event event) {
    setState(() {
      if (_editing != null) _input.clear();
      _editing = null;
      _replyTo = event;
      _selected = null;
      _channelRoomId = event.room.id;
      _channelPicked = true;
    });
    _focus.requestFocus();
  }

  Future<void> _send() async {
    if (_pendingEmailRoomId != null) return;
    final editing = _editing;
    if (editing != null) {
      final text = _input.text.trim();
      if (text.isEmpty) return;
      unawaited(
        editing.room
            .sendTextEvent(text, editEventId: editing.eventId)
            .catchError((Object e, StackTrace s) {
              Logs().w('Änderung nicht gesendet', e, s);
              return null;
            }),
      );
      setState(() {
        _editing = null;
        _input.clear();
      });
      return;
    }
    final text = _input.text.trim();
    final room = _channel?.room;
    final files = List<XFile>.of(_attachments);
    if (room == null || (text.isEmpty && files.isEmpty)) return;
    final proceed = await showTrustUserInRoomDialog(context, room);
    if (!mounted || !proceed) return;
    final replyTo = _replyTo;
    // Messenger (Raum): im Thread geht alles in den Thread.
    final thread = _thread?.roomId == room.id ? _thread : null;
    final threadLastEventId = thread == null
        ? null
        : threadLastEventIdOf(
            _timelines[room.id]?.events ?? const [],
            thread.rootEventId,
          );
    Future<void> sendText() => room.sendTextEvent(
      text,
      inReplyTo: replyTo,
      threadRootEventId: thread?.rootEventId,
      threadLastEventId: threadLastEventId,
    );
    if (files.isEmpty) {
      unawaited(
        sendText().catchError(
          (Object e, StackTrace s) =>
              Logs().w('Nachricht nicht gesendet', e, s),
        ),
      );
    } else {
      // Erst die Dateien, dann der Text (bei einer Datei als Bildunterschrift).
      unawaited(
        sendAttachmentsThenText(
          context: context,
          room: room,
          files: files,
          text: text,
          sendText: sendText,
          inReplyTo: replyTo,
          threadRootEventId: thread?.rootEventId,
          threadLastEventId: threadLastEventId,
        ),
      );
    }
    setState(() {
      _input.clear();
      _replyTo = null;
      _attachments.clear();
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
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _attachments.isNotEmpty) {
      setState(_attachments.clear);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Messenger: Die Einstellungen eines Raums (Mitglieder, Verschlüsselung
  /// …); `/rooms/<id>` selbst führt ja wieder hierher.
  void _openDetails(String roomId) {
    // Messenger (Raum): Details nur für beigetretene Räume (nicht für
    // Einladung und Archiv); breit als dritte Spalte neben dem Verlauf.
    if (_chat?.chatOf(roomId)?.room.membership != Membership.join) return;
    if (FluffyThemes.isThreeColumnMode(context)) {
      _toggleDetailsColumn(_chat?.chatOf(roomId)?.room);
      return;
    }
    context.push('/rooms/$roomId/details');
  }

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
                    'Diesen Chat gibt es nicht mehr.',
                    textAlign: TextAlign.center,
                  ),
                )
              : const CircularProgressIndicator.adaptive(),
        ),
      );
    }
    // Messenger: Benachrichtigungen für die Räume dieses Chats schweigen,
    // solange er offen ist (MatrixState.activeRoomIds).
    OpenPersonChat.set(this, {
      for (final c in chat.chats) c.room.id,
    }, _channel?.room.id);
    final selected = _selected;
    // Messenger (Raum): Einladung, Archiv, ersetzter oder verlassener Raum.
    final stateRoom = (_channel ?? chat.newestChat).room;
    final banner = roomStateBannerOf(stateRoom);
    final page = Scaffold(
      appBar: selected != null
          ? _selectionAppBar(context, selected)
          : _appBar(context, chat),
      body: DropTarget(
        onDragDone: (details) {
          setState(() => _dragging = false);
          _addFiles(details.files);
        },
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        child: Stack(
          children: [
            Column(
              children: [
                // Messenger (Raum): Thread-Leiste, Einladungskarte statt
                // Verlauf, Zustandsleiste statt oder über dem Eingabefeld.
                if (_thread != null) PersonChatThreadBar(onClose: _closeThread),
                Expanded(
                  child: banner == RoomStateBanner.invite
                      ? RoomInviteCard(stateRoom)
                      : _timeline(context, chat),
                ),
                if (banner != RoomStateBanner.none)
                  RoomStateBar(room: stateRoom, banner: banner),
                if (!roomStateHidesComposer(
                  banner,
                  onlyRoom: chat.chats.length == 1,
                ))
                  _composer(context, chat),
              ],
            ),
            if (_dragging)
              Positioned.fill(
                child: Container(
                  color: Theme.of(
                    context,
                  ).scaffoldBackgroundColor.withAlpha(230),
                  alignment: Alignment.center,
                  child: const Icon(Icons.upload_outlined, size: 100),
                ),
              ),
          ],
        ),
      ),
    );
    // Messenger (Raum): auf breiten Bildschirmen die Details als dritte
    // Spalte, wie im Einzelchat.
    final detailsRoom = _detailsColumnRoom;
    if (detailsRoom == null) return page;
    return Row(
      children: [
        Expanded(child: page),
        RoomDetailsColumn(
          room: detailsRoom,
          onClose: () => _toggleDetailsColumn(null),
        ),
      ],
    );
  }

  /// Die Nummern der Person: aus dem Adressbuch (mit Etikett), dann die der
  /// Telefon-Chats (WhatsApp, Signal), ohne doppelte.
  List<(String, String)> _phoneNumbers(PersonChat chat) {
    final seen = <String>{};
    final numbers = <(String, String)>[];
    void add(String label, String raw) {
      final number = raw.replaceAll(RegExp(r'[^\d+*#]'), '');
      final digits = number.replaceAll(RegExp(r'\D'), '');
      if (digits.isEmpty) return;
      // +49 171 … und 0171 … sind dieselbe Nummer.
      final key = digits.length > 9
          ? digits.substring(digits.length - 9)
          : digits;
      if (seen.add(key)) numbers.add((label, number));
    }

    // Messenger: Räume ohne Person (Gruppen, Bots) haben kein Telefon.
    if (chat.isRoomOnly) return numbers;
    for (final phone in chat.person!.phones) {
      add(phone.label, phone.value);
    }
    for (final c in chat.chats) {
      final digits = directChatPhoneDigits(c.room);
      if (digits != null) add('', '+$digits');
    }
    return numbers;
  }

  PreferredSizeWidget _appBar(BuildContext context, PersonChat chat) => AppBar(
    automaticallyImplyLeading: false,
    leading: FluffyThemes.isColumnMode(context)
        ? null
        : BackButton(onPressed: () => context.go('/rooms')),
    titleSpacing: FluffyThemes.isColumnMode(context) ? 24 : 0,
    // Tipp auf Bild oder Namen: die Kontaktkarte der Person, bei einem Raum
    // ohne Person (Gruppe, Bot) dessen Details.
    title: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => chat.isRoomOnly
          ? _openDetails(chat.chats.first.room.id)
          : context.push(
              Uri(
                path: '/rooms/contacts',
                queryParameters: {'room': chat.chats.first.room.id},
              ).toString(),
            ),
      child: Row(
        children: [
          _avatar(chat),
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
                    for (final network in chat.pendingNetworks)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Opacity(
                          opacity: 0.45,
                          child: NetworkLogo(network, size: 14),
                        ),
                      ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: PersonStatus(
                        [for (final c in chat.chats) c.room],
                        key: ValueKey(chat.chats.map((c) => c.room.id).join()),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      // Messenger (Raum): Anruf (MatrixRTC) im gewählten Raum.
      if ((_channel ?? chat.newestChat).room case final room
          when room.membership == Membership.join)
        RoomCallButton(room, key: ValueKey('call_${room.id}')),
      if (_phoneNumbers(chat) case final numbers when numbers.isNotEmpty)
        // Anruf und SMS über das Telefon, wie im Kopf des Einzelchats.
        PopupMenuButton<Uri>(
          icon: const Icon(Icons.phone_forwarded_outlined),
          tooltip: 'Über Telefon anrufen',
          onSelected: launchUrl,
          itemBuilder: (_) => [
            for (final (label, number) in numbers) ...[
              PopupMenuItem(
                value: Uri(scheme: 'tel', path: number),
                child: ListTile(
                  leading: const Icon(Icons.call_outlined),
                  title: const Text('Anrufen'),
                  subtitle: Text(label.isEmpty ? number : '$label · $number'),
                ),
              ),
              PopupMenuItem(
                value: Uri(scheme: 'sms', path: number),
                child: ListTile(
                  leading: const Icon(Icons.sms_outlined),
                  title: const Text('SMS'),
                  subtitle: Text(label.isEmpty ? number : '$label · $number'),
                ),
              ),
            ],
          ],
        ),
      // Messenger (Raum): Einladung und Archiv haben keine Details.
      if (chat.chats.first.room.membership != Membership.join)
        const SizedBox.shrink()
      else if (chat.chats.length == 1)
        IconButton(
          icon: const Icon(Icons.info_outlined),
          tooltip: 'Chat-Details (${chat.chats.first.network.label})',
          onPressed: () => _openDetails(chat.chats.first.room.id),
        )
      else
        PopupMenuButton<String>(
          icon: const Icon(Icons.info_outlined),
          tooltip: 'Chat-Details',
          onSelected: _openDetails,
          itemBuilder: (context) => [
            for (final c in chat.chats)
              PopupMenuItem(
                value: c.room.id,
                child: PersonRoomTile(
                  c,
                  title: 'Chat-Details (${c.network.label})',
                ),
              ),
          ],
        ),
      // Messenger (Raum): Suche, Verschlüsselung, Verlassen … des gewählten
      // Raums.
      if ((_channel ?? chat.newestChat).room case final room
          when room.membership == Membership.join)
        ChatSettingsPopupMenu(room, false, key: ValueKey('menu_${room.id}')),
    ],
  );

  /// Bild der Person, bei einem Raum ohne Person das Raumbild wie in der
  /// Chatliste.
  Widget _avatar(PersonChat chat, {double size = 36}) {
    final person = chat.person;
    if (person != null) return PersonAvatar(person, size: size);
    final room = chat.chats.first.room;
    return Avatar(
      mxContent: room.avatar,
      name: room.getDisplayNameWithoutBots(MatrixLocals(L10n.of(context))),
      size: size,
    );
  }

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
        // Messenger (Raum): im Thread antworten.
        if (_thread == null &&
            event.room.canSendDefaultMessages &&
            event.status.isSynced &&
            event.relationshipType != RelationshipTypes.thread)
          IconButton(
            icon: const Icon(Icons.message_outlined),
            tooltip: 'Im Thread antworten',
            onPressed: () => _enterThread(event.room, event.eventId),
          ),
        if (_canEdit(event))
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Bearbeiten',
            onPressed: () => _startEdit(event),
          ),
        IconButton(
          icon: const Icon(Icons.copy_outlined),
          tooltip: 'Kopieren',
          onPressed: () => _copy(event),
        ),
        if (!event.status.isSent || event.canRedact)
          IconButton(
            icon: const Icon(Icons.delete_outlined),
            tooltip: 'Löschen',
            onPressed: () => _delete(event),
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
                  // Messenger (Raum): Thread-Wurzeln mit „n Antworten“.
                  enterThread: _thread == null
                      ? (id) => _enterThread(event.room, id)
                      : null,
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

  /// Höhe der Knöpfe neben dem Eingabefeld wie im normalen Chat, damit
  /// Kanal-Logo, ⊕, Eingabe und Senden auf einer Linie sitzen.
  static const double _controlHeight = ChatInputRow.height;

  void _addFiles(Iterable<XFile> files) {
    if (files.isEmpty || !mounted) return;
    setState(() => _attachments.addAll(files));
    _focus.requestFocus();
  }

  Future<void> _onAddAction(Room room, AddPopupMenuActions action) async {
    if (action == AddPopupMenuActions.photoCamera ||
        action == AddPopupMenuActions.videoCamera) {
      _focus.unfocus();
    }
    final files = await runAddPopupMenuAction(context, room, action);
    _addFiles(files);
  }

  /// Einfügen wie im normalen Chat: Dateien oder ein Bild aus der
  /// Zwischenablage kommen in die Anhangsleiste, sonst wird Text eingefügt.
  Future<void> _pasteFromClipboard() async {
    final files = await Pasteboard.files();
    if (files.isNotEmpty) {
      _addFiles(files.map(XFile.new));
      return;
    }
    final image = await Pasteboard.image;
    if (image != null) {
      _addFiles([imageXFileFromBytes(image)]);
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

  List<Emoji> _suggestionEmojis(BuildContext context) => getDefaultEmojiLocale(
    AppSettings.emojiSuggestionLocale.value.isNotEmpty
        ? Locale(AppSettings.emojiSuggestionLocale.value)
        : Localizations.localeOf(context),
  ).fold([], (emojis, category) => emojis..addAll(category.emoji));

  Widget _composer(BuildContext context, PersonChat chat) {
    final theme = Theme.of(context);
    final channel = _channel ?? chat.newestChat;
    final replyTo = _replyTo;
    final editing = _editing;
    final pendingEmail = _pendingEmailRoomId != null;
    final canSend =
        !pendingEmail &&
        (_input.text.trim().isNotEmpty || _attachments.isNotEmpty);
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
                  if (editing != null)
                    _replyBar(
                      context,
                      editing,
                      label: 'Bearbeiten',
                      onClose: () => setState(() {
                        _editing = null;
                        _input.clear();
                      }),
                    )
                  else if (replyTo != null)
                    _replyBar(context, replyTo),
                  if (_attachments.isNotEmpty)
                    AttachmentTray(
                      files: _attachments,
                      onRemove: (file) =>
                          setState(() => _attachments.remove(file)),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      PopupMenuButton<String>(
                        tooltip: 'Kanal wählen',
                        onSelected: _onChannelChoice,
                        itemBuilder: (context) => [
                          for (final c in chat.chats)
                            PopupMenuItem(
                              value: c.room.id,
                              child: PersonRoomTile(
                                c,
                                selected: c.room.id == channel.room.id,
                              ),
                            ),
                          if (chat.person case final person?)
                            for (final start in _startChoices(person))
                              PopupMenuItem(
                                value:
                                    '$_startChoice${start.network.name}:${start.identifier}',
                                child: ListTile(
                                  leading: NetworkLogo(start.network, size: 28),
                                  title: Text(start.network.label),
                                  subtitle: Text(
                                    start.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.add),
                                ),
                              ),
                          for (final address
                              in chat.person?.emailsWithoutChat ??
                                  const <String>[])
                            PopupMenuItem(
                              value: '$_emailChoice$address',
                              child: ListTile(
                                leading: NetworkLogo(
                                  ChatNetwork.email,
                                  size: 28,
                                ),
                                title: Text(ChatNetwork.email.label),
                                subtitle: Text(
                                  address,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.add),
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
                                if (pendingEmail)
                                  const SizedBox.square(
                                    dimension: 24,
                                    child: CircularProgressIndicator.adaptive(
                                      strokeWidth: 2,
                                    ),
                                  )
                                else
                                  NetworkLogo(channel.network, size: 24),
                                const Icon(Icons.arrow_drop_down, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        height: _controlHeight,
                        child: Center(
                          child: AddAttachmentMenuButton(
                            onSelected: (action) =>
                                _onAddAction(channel.room, action),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.0),
                          child: Actions(
                            actions: kIsWeb
                                ? {}
                                : <Type, Action<Intent>>{
                                    PasteTextIntent:
                                        CallbackAction<PasteTextIntent>(
                                          onInvoke: (_) =>
                                              _pasteFromClipboard(),
                                        ),
                                  },
                            child: InputBar(
                              room: channel.room,
                              minLines: 1,
                              maxLines: 8,
                              autofocus: !PlatformInfos.isMobile,
                              keyboardType: TextInputType.multiline,
                              textInputAction:
                                  AppSettings.sendOnEnter.value &&
                                      PlatformInfos.isMobile
                                  ? TextInputAction.send
                                  : null,
                              onSubmitted: (_) => _send(),
                              onSubmitImage: (image) {
                                if (image != null) {
                                  _addFiles([imageXFileFromBytes(image)]);
                                }
                              },
                              onInsertFile: (file) => _addFiles([file]),
                              focusNode: _focus,
                              controller: _input,
                              onChanged: (_) => setState(() {}),
                              suggestionEmojis: _suggestionEmojis(context),
                              decoration: InputDecoration(
                                contentPadding: const EdgeInsets.only(
                                  left: 6.0,
                                  right: 6.0,
                                  bottom: 6.0,
                                  top: 3.0,
                                ),
                                counter: const SizedBox.shrink(),
                                // Im Mail-Chat wird jede Nachricht eine neue
                                // Mail (vgl. ChatInputRow).
                                hintText: pendingEmail
                                    ? 'Mail-Chat wird angelegt …'
                                    : channel.network == ChatNetwork.email
                                    ? 'Neue Mail: erste Zeile ist der Betreff'
                                    : 'Nachricht über ${channel.network.label}',
                                hintMaxLines: 1,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                filled: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox.square(
                        dimension: _controlHeight,
                        child: Center(
                          child: IconButton(
                            key: const Key('person_chat_send_button'),
                            icon: const Icon(Icons.send_outlined),
                            tooltip: L10n.of(context).send,
                            onPressed: canSend ? _send : null,
                            style: canSend
                                ? IconButton.styleFrom(
                                    backgroundColor: theme.bubbleColor,
                                    foregroundColor: theme.onBubbleColor,
                                  )
                                : null,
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

  Widget _replyBar(
    BuildContext context,
    Event event, {
    String? label,
    VoidCallback? onClose,
  }) {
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
        : event.senderFromMemoryOrFallback.calcCleanDisplayname();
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
              label == null ? 'Antwort an $sender: $body' : '$label: $body',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: L10n.of(context).close,
            onPressed: onClose ?? () => setState(() => _replyTo = null),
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
