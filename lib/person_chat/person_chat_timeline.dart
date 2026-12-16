part of 'person_chat_page.dart';

/// Messenger (Verlauf): Was der Einzelchat (lib/pages/chat/chat.dart) am
/// Verlauf kann, für den gemischten Verlauf des Personen-Chats: Sprung zu
/// einer Nachricht (auch zur Antwort-Vorlage), Linie „ungelesen“ und Sprung
/// dorthin, Knopf „nach unten“, neue Nachrichten gleiten herein, Statusgruppen
/// aufklappen, Lesemarken wie im Einzelchat und Tipp-Meldungen in den Kanal.
///
/// Als `part`, damit es an die Felder der Seite kommt; die Seite ruft es nur
/// an wenigen, mit `Messenger (Verlauf)` markierten Stellen auf.
mixin _PersonChatTimeline on State<PersonChatPage> {
  /// Die Seite selbst, für ihre Felder (Zeitleisten, Verlauf, Kanal …).
  _PersonChatPageState get _page => this as _PersonChatPageState;

  /// Nachricht, zu der zuletzt gesprungen wurde; sie ist hervorgehoben.
  String? _highlightEventId;

  /// Schlüssel (transactionId ?? eventId) der Nachricht, die gerade
  /// hereingleitet.
  String? _animateInKey;

  /// Aufgeklappte Statusereignisse.
  final Set<String> _expandedEventIds = {};

  /// Je Raum mit ungelesenen Nachrichten die zuletzt gelesene (`fullyRead`)
  /// beim Öffnen; daraus steht die Linie „ungelesen“ bis zum Schließen.
  final Map<String, String> _unreadFrom = {};
  final Set<String> _unreadCaptured = {};

  /// Erst positioniert (Sprungziel oder ungelesen), dann Lesemarken.
  bool _initialPositioned = false;
  bool _showUnreadBanner = false;
  bool _jumping = false;
  bool _loadingNewer = false;

  Timer? _typingCoolDown;
  Timer? _typingTimeout;

  /// Raum, dem gerade „tippt“ gemeldet ist.
  Room? _typingRoom;

  @override
  void didUpdateWidget(covariant PersonChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final eventId = widget.eventId;
    if (eventId != null && eventId != oldWidget.eventId && _initialPositioned) {
      final roomId = widget.roomId ?? _roomOfEvent(eventId);
      if (roomId != null) unawaited(jumpToEvent(roomId, eventId));
    }
  }

  @override
  void dispose() {
    _stopTyping();
    _typingTimeout?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Sprungmodus: eine Zeitleiste um ein Sprungziel (allowNewEvent false).

  bool get _inJumpMode =>
      _page._timelines.values.any((t) => t.canRequestFuture);

  /// Zeitleisten, die die untere Grenze des gemischten Verlaufs bestimmen: im
  /// Sprungmodus nur die um das Sprungziel (die übrigen Räume zeigen dort nur,
  /// was sie schon geladen haben), sonst alle.
  Iterable<Timeline> get _windowTimelines {
    final jumped = _page._timelines.values
        .where((t) => t.canRequestFuture)
        .toList();
    return jumped.isEmpty ? _page._timelines.values : jumped;
  }

  /// Obere Grenze im Sprungmodus: Neueres fehlt in der Sprung-Zeitleiste
  /// noch, also wird es auch aus den übrigen Räumen nicht gezeigt.
  DateTime? _windowUpper() {
    DateTime? upper;
    for (final t in _page._timelines.values) {
      if (!t.canRequestFuture || t.events.isEmpty) continue;
      final newest = t.events.first.originServerTs;
      if (upper == null || newest.isBefore(upper)) upper = newest;
    }
    return upper;
  }

  /// Ob [event] im gemischten Verlauf steht (Typ und Sprungfenster).
  bool _showInMerge(Event event, DateTime? upper) =>
      isShownInPersonChat(event) &&
      (upper == null || !event.originServerTs.isAfter(upper));

  int _indexOfEvent(String eventId) =>
      _page._items.indexWhere((i) => i.event.eventId == eventId);

  String? _roomOfEvent(String eventId) => _page._timelines.values
      .firstWhereOrNull((t) => t.events.any((e) => e.eventId == eventId))
      ?.room
      .id;

  /// Springt zur Nachricht [eventId] im Raum [roomId], hebt sie hervor und
  /// lädt ihren Raum dafür nötigenfalls um sie herum neu (Sprungmodus; unten
  /// erscheint dann „Neuere Nachrichten laden“). Für `?event=`, das Tippen auf
  /// eine Antwort-Vorlage und andere (Suche, angeheftete Nachrichten).
  Future<void> jumpToEvent(
    String roomId,
    String eventId, {
    bool highlight = true,
  }) async {
    var timeline = _page._timelines[roomId];
    // Nachrichten in Threads stehen nicht im Verlauf: zu ihrem Anfang.
    final inThread = timeline?.events.firstWhereOrNull(
      (e) => e.eventId == eventId,
    );
    if (inThread?.relationshipType == RelationshipTypes.thread) {
      eventId = inThread!.relationshipEventId ?? eventId;
    }
    if (highlight) setState(() => _highlightEventId = eventId);
    var index = _indexOfEvent(eventId);
    // Geladen, aber über der Grenze: die übrigen Räume holen auf.
    for (
      var round = 0;
      index == -1 &&
          round < 5 &&
          _page._hasMoreHistory &&
          (timeline?.events.any((e) => e.eventId == eventId) ?? false);
      round++
    ) {
      await _page._requestHistory(force: true);
      if (!mounted) return;
      timeline = _page._timelines[roomId];
      index = _indexOfEvent(eventId);
    }
    if (index == -1) {
      if (!await _loadEventContext(roomId, eventId) || !mounted) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      index = _indexOfEvent(eventId);
    }
    if (index == -1) return;
    await _scrollToItem(index);
  }

  Future<void> _scrollToItem(int index) async {
    if (!_page._scroll.hasClients) await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_page._scroll.hasClients) return;
    await _page._scroll.scrollToIndex(
      index,
      duration: FluffyThemes.animationDuration,
      preferPosition: AutoScrollPosition.middle,
    );
  }

  /// Lädt den Raum um [eventId] herum (wie `scrollToEventId` im Einzelchat).
  Future<bool> _loadEventContext(String roomId, String eventId) async {
    final room = _page._client.getRoomById(RoomId(roomId));
    if (room == null || !isJumpableEventId(eventId)) return false;
    setState(() => _jumping = true);
    final Timeline timeline;
    try {
      timeline = await room.getTimeline(
        onUpdate: () => _page._onUpdate(roomId),
        onInsert: (i) => _onInsert(roomId, i),
        eventContextId: EventId(eventId),
      );
    } catch (e, s) {
      Logs().w('Zeitleiste um $eventId nicht geladen', e, s);
      if (mounted) {
        setState(() => _jumping = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context).messageNotFound)),
        );
      }
      return false;
    }
    if (!mounted || _page._chat?.chatOf(roomId) == null) {
      timeline.cancelSubscriptions();
      return false;
    }
    _page._timelines.remove(roomId)?.cancelSubscriptions();
    _page._timelines[roomId] = timeline;
    _page._exhausted.remove(roomId);
    timeline.requestKeys(onlineKeyBackupOnly: false);
    setState(() {
      _jumping = false;
      _page._historyStalled = false;
      _page._merge();
    });
    return true;
  }

  /// Im Sprungmodus: neuere Nachrichten der Sprung-Zeitleisten laden. Ist
  /// eine wieder in der Gegenwart, endet der Sprungmodus von selbst.
  Future<void> _requestNewer() async {
    final jumped = _page._timelines.values
        .where((t) => t.canRequestFuture)
        .toList();
    if (jumped.isEmpty || _loadingNewer) return;
    setState(() => _loadingNewer = true);
    try {
      await Future.wait(
        jumped.map((t) => t.requestFuture(historyCount: _historyCount)),
      );
    } catch (e, s) {
      Logs().w('Neuere Nachrichten nicht geladen', e, s);
    }
    if (!mounted) return;
    setState(() {
      _loadingNewer = false;
      _page._merge();
    });
    _page._setReadMarkers();
  }

  /// Knopf „nach unten“ und nach dem Senden: zurück in die Gegenwart (die
  /// Sprung-Zeitleisten werden neu geladen) und ganz nach unten.
  Future<void> _scrollToBottom() async {
    final jumped = [
      for (final t in _page._timelines.values)
        if (t.canRequestFuture) t.room,
    ];
    if (jumped.isNotEmpty) {
      setState(() {
        for (final room in jumped) {
          _page._timelines.remove(room.id)?.cancelSubscriptions();
          _page._loading.add(room.id);
        }
        _highlightEventId = null;
        _page._merge();
      });
      await Future.wait(jumped.map(_page._loadTimeline));
      if (!mounted) return;
    }
    if (_page._scroll.hasClients) _page._scroll.jumpTo(0);
  }

  /// Ungelesene Nachrichten aller Räume, für den Knopf „nach unten“.
  int get _unreadCount =>
      _page._chat?.chats.fold<int>(
        0,
        (sum, c) => sum + c.room.notificationCount,
      ) ??
      0;

  // ---------------------------------------------------------------------
  // Ungelesen: Linie, Sprung beim Öffnen, Leiste „weiter oben“.

  /// Merkt sich beim ersten Laden eines Raums, bis wohin er gelesen war (vor
  /// den eigenen Lesemarken), wie `readMarkerEventId` im Einzelchat.
  /// Immer `fullyRead`, auch wenn die letzte Nachricht eine Thread-Antwort ist
  /// (krille-chan/fluffychat#3697): die Thread-Wurzel wäre nur ein
  /// Scroll-Ziel, als Linie ließe sie neuere Nachrichten gelesen aussehen.
  void _captureUnread(Room room) {
    if (!_unreadCaptured.add(room.id)) return;
    if (!room.hasNewMessages || room.fullyRead.isEmpty) return;
    _unreadFrom[room.id] = room.fullyRead;
  }

  UnreadPosition _unreadPosition() {
    final me = _page._client.userID;
    final readUpTo = <String, DateTime?>{};
    _unreadFrom.forEach((roomId, eventId) {
      final timeline = _page._timelines[roomId];
      if (timeline == null) return;
      readUpTo[roomId] = timeline.events
          .firstWhereOrNull((e) => e.eventId == eventId)
          ?.originServerTs;
    });
    return unreadPosition([
      for (final i in _page._items)
        (
          roomId: i.event.room.id,
          time: i.event.originServerTs,
          own: i.event.senderId == me,
        ),
    ], readUpTo);
  }

  /// Index des Eintrags, unter dem die Linie „ungelesen“ steht.
  int? _readMarkerIndex() => _unreadPosition().markerIndex(_page._items.length);

  /// Nach jedem geladenen Raum: sind alle da, einmal zum Sprungziel
  /// (`?event=`) oder zur ersten ungelesenen Nachricht.
  void _positionInitially() {
    if (_initialPositioned ||
        _page._loading.isNotEmpty ||
        _page._timelines.isEmpty) {
      return;
    }
    _initialPositioned = true;
    final eventId = widget.eventId;
    if (eventId != null) {
      final roomId = widget.roomId ?? _roomOfEvent(eventId);
      if (roomId != null) {
        unawaited(jumpToEvent(roomId, eventId));
        return;
      }
    }
    final position = _unreadPosition();
    if (position.oldestUnread == null && position.complete) return;
    if (!position.complete) {
      setState(() => _showUnreadBanner = true);
      return;
    }
    final index = position.markerIndex(_page._items.length);
    if (index != null && index > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToItem(index);
      });
    }
  }

  /// Leiste „Springen“: lädt nach, bis die Linie im Verlauf liegt.
  Future<void> _jumpToFirstUnread() async {
    var position = _unreadPosition();
    for (var round = 0; round < 10 && !position.complete; round++) {
      if (!_page._hasMoreHistory) break;
      await _page._requestHistory(force: true);
      if (!mounted) return;
      position = _unreadPosition();
    }
    setState(() => _showUnreadBanner = false);
    final index =
        position.markerIndex(_page._items.length) ?? position.oldestUnread;
    if (index != null) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) await _scrollToItem(index);
    }
    _page._setReadMarkers();
  }

  void _closeUnreadBanner() {
    setState(() => _showUnreadBanner = false);
    _page._setReadMarkers();
  }

  // ---------------------------------------------------------------------
  // Lesemarken wie im Einzelchat.

  bool get _mayReadMarkers => _initialPositioned && !_showUnreadBanner;

  /// Ob ein Raum als gelesen markiert werden soll, und wenn ja das neueste
  /// gesendete Ereignis (um dieselbe Marke nicht zweimal zu schicken). Nichts
  /// im Sprungmodus und wenn nichts ungelesen ist. Wohin Lesemarke und
  /// Bestätigung genau kommen, entscheidet `markAsRead` (#3764).
  String? _readMarkerTarget(Timeline timeline) {
    if (timeline.canRequestFuture || timeline.events.isEmpty) return null;
    final room = timeline.room;
    if (!room.hasNewMessages && room.notificationCount == 0) return null;
    // Noch nicht gesendete Nachrichten bekommen keine Lesemarke.
    return timeline.events
        .firstWhereOrNull((event) => event.status.isSynced)
        ?.eventId;
  }

  // ---------------------------------------------------------------------
  // Neue Nachrichten gleiten herein.

  void _onInsert(String roomId, int index) {
    if (index > 0) return;
    final first = _page._timelines[roomId]?.events.firstOrNull;
    if (first == null) return;
    final key = first.transactionId ?? first.eventId;
    _animateInKey = key;
    Future.delayed(FluffyThemes.animationDuration, () {
      if (_animateInKey == key) _animateInKey = null;
    });
  }

  // ---------------------------------------------------------------------
  // Statusgruppen aufklappen.

  void _expandFrom(int index, bool expand) {
    final items = _page._items;
    setState(() {
      for (var i = index; i < items.length; i++) {
        final event = items[i].event;
        if (!event.isCollapsedState) return;
        if (expand) {
          _expandedEventIds.add(event.eventId);
        } else {
          _expandedEventIds.remove(event.eventId);
        }
      }
    });
  }

  // ---------------------------------------------------------------------
  // Tipp-Meldungen, nur in den gewählten Kanal (vgl. onInputBarChanged).

  void _onTypingInput(String text) {
    final room = _page._channel?.room;
    if (!AppSettings.sendTypingNotifications.value || room == null) return;
    if (_typingRoom != null && _typingRoom!.id != room.id) _stopTyping();
    if (text.isEmpty) {
      _stopTyping();
      return;
    }
    _typingCoolDown?.cancel();
    _typingCoolDown = Timer(const Duration(seconds: 2), _stopTyping);
    // Nach 30 Sekunden läuft die Meldung beim Server ab: neu melden.
    _typingTimeout ??= Timer(const Duration(seconds: 30), () {
      _typingTimeout = null;
      _typingRoom = null;
    });
    if (_typingRoom == null) {
      _typingRoom = room;
      _setTyping(room, true);
    }
  }

  void _stopTyping() {
    _typingCoolDown?.cancel();
    _typingCoolDown = null;
    final room = _typingRoom;
    _typingRoom = null;
    if (room != null) _setTyping(room, false);
  }

  static void _setTyping(Room room, bool typing) => unawaited(
    room
        .setTyping(
          typing,
          timeout: typing ? const Duration(seconds: 30).inMilliseconds : null,
        )
        .catchError(
          (Object e) => Logs().v('Tipp-Meldung für ${room.id} nicht gesendet'),
        ),
  );

  // ---------------------------------------------------------------------
  // Widgets um den Verlauf.

  /// Leiste „ungelesen“, Ladeanzeige beim Sprung und der Knopf „nach unten“
  /// über dem Verlauf. Der Hintergrund liegt darunter, hinter Verlauf und
  /// Eingabe ([TimelineBackdropArea] in `_scaffold`).
  Widget _timelineOverlays(Widget list) => Stack(
    fit: StackFit.expand,
    children: [
      list,
      // Messenger (Bewegung): Leiste und Knopf erscheinen und gehen sanft.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: MotionReveal(
          child: _showUnreadBanner
              ? UnreadBanner(
                  onJump: _jumpToFirstUnread,
                  onClose: _closeUnreadBanner,
                )
              : null,
        ),
      ),
      Positioned(
        top: 16,
        left: 0,
        right: 0,
        child: Center(
          child: MotionPop(
            visible: _jumping,
            child: const CircularProgressIndicator.adaptive(),
          ),
        ),
      ),
      Positioned(
        right: 16,
        bottom: 16,
        child: MotionPop(
          visible: _page._scrolledUp || _inJumpMode,
          alignment: Alignment.bottomCenter,
          child: ScrollDownButton(
            unread: _unreadCount,
            onPressed: _scrollToBottom,
          ),
        ),
      ),
    ],
  );

  /// Unter der neuesten Nachricht: im Sprungmodus „Neuere laden“, sonst wer
  /// tippt (alle Räume) und der Hinweis auf ungeprüfte Geräte des Kanals.
  Widget _timelineBottom(Map<String, ChatNetwork> networks) {
    if (_inJumpMode) {
      return LoadNewerButton(loading: _loadingNewer, onPressed: _requestNewer);
    }
    final channel = _page._channel;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PersonTypingIndicators(
          rooms: [for (final c in _page._chat?.chats ?? const []) c.room],
          networks: networks,
        ),
        if (channel != null) EncryptionInfo(room: channel.room),
      ],
    );
  }

  /// Die neueste eigene Nachricht je Raum (für „gesehen von“).
  Set<String> _latestOwnEventIds() {
    final me = _page._client.userID;
    return latestOwnEventIds([
      for (final i in _page._items)
        (
          roomId: i.event.room.id,
          eventId: i.event.eventId,
          own: i.event.senderId == me,
          isState: i.event.isState,
        ),
    ]);
  }
}
