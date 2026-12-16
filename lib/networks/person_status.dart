import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Was die Bridges über eine Person melden: online, zuletzt online, das
/// laufende Spiel.
///
/// - WhatsApp und Telegram (eigene Patches der Bridges): Status des Ghosts;
///   offline mit `last_seen:<Unix-Sekunden>` als Statusnachricht.
/// - Echte Matrix-Nutzer: Status und letzte Aktivität.
/// - Steam: Das Spiel steht im Thema des Chats (presence_topic der Bridge).
/// - Signal, Discord, Google Chat, Mail: nichts.
class PersonStatus extends StatefulWidget {
  final List<Room> rooms;
  final TextStyle? style;

  const PersonStatus(this.rooms, {this.style, super.key});

  @override
  State<PersonStatus> createState() => _PersonStatusState();
}

class _PersonStatusState extends State<PersonStatus> {
  final _presences = <String, CachedPresence>{};
  StreamSubscription? _presenceSub;
  StreamSubscription? _syncSub;
  Timer? _tick;

  List<String> get _userIds => [
    for (final room in widget.rooms)
      if (room.directChatMatrixID case final id?)
        if (!isBridgeBot(id)) id,
  ];

  @override
  void initState() {
    super.initState();
    final client = Matrix.of(context).client;
    final ids = _userIds.toSet();
    for (final id in ids) {
      client.fetchCurrentPresence(UserId(id)).then((p) {
        if (mounted) setState(() => _presences.putIfAbsent(id, () => p));
      });
    }
    _refreshPresences();
    _presenceSub = client.onPresenceChanged.stream
        .where((p) => ids.contains(p.userid))
        .listen((p) {
          if (mounted) setState(() => _presences[p.userid] = p);
        });
    final roomIds = {for (final r in widget.rooms) r.id};
    _syncSub = client.onSync.stream
        .where((s) => s.rooms?.join?.keys.any(roomIds.contains) ?? false)
        .listen((_) {
          if (mounted) setState(() {});
        });
    // „vor 3 Min.“ und das Ende von „online“ auch ohne neue Ereignisse.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
      _refreshPresences();
    });
    _announceViewing();
    _viewingTick = Timer.periodic(
      viewingChatInterval,
      (_) => _announceViewing(),
    );
  }

  Timer? _viewingTick;

  /// Fragt den Status beim Server ab. `fetchCurrentPresence` liefert, was
  /// einmal im Speicher oder in der Datenbank steht (auch „nie gesehen“), und
  /// fragt danach nie wieder; die Bridge setzt den Status aber oft erst, wenn
  /// der Chat offen ist (WhatsApp nach „Chat geöffnet“).
  Future<void> _refreshPresences() async {
    final client = Matrix.of(context).client;
    for (final id in _userIds.toSet()) {
      try {
        final result = await client.getPresence(UserId(id));
        final p = CachedPresence.fromPresenceResponse(result, UserId(id));
        // ignore: deprecated_member_use
        client.presences[id] = p;
        unawaited(client.database.storePresence(UserId(id), p));
        if (mounted) setState(() => _presences[id] = p);
      } catch (e) {
        Logs().v('Status von $id nicht abgefragt', e);
      }
    }
  }

  /// WhatsApp meldet den Status eines Kontakts nur, wenn die Bridge ihn
  /// abonniert hat; das tut sie beim Event „Chat geöffnet“ (Patch der Bridge,
  /// messenger_viewing.go). Nur im Vordergrund, damit WhatsApp einen nicht
  /// dauerhaft als online sieht.
  void _announceViewing() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    var announced = false;
    for (final room in widget.rooms) {
      if (roomNetwork(room) != ChatNetwork.whatsapp ||
          room.directChatMatrixID == null ||
          room.membership != Membership.join) {
        continue;
      }
      unawaited(announceViewingChat(room));
      announced = true;
    }
    // Die Bridge abonniert den Status und setzt ihn nach etwa einer Sekunde.
    if (announced) {
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) _refreshPresences();
      });
    }
  }

  @override
  void dispose() {
    _presenceSub?.cancel();
    _syncSub?.cancel();
    _tick?.cancel();
    _viewingTick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = personStatusText(
      l10n: L10n.of(context),
      presences: _presences.values.toList(),
      games: [
        for (final room in widget.rooms)
          if (roomNetwork(room) == ChatNetwork.steam) room.topic.trim(),
      ],
      now: DateTime.now(),
    );
    // Messenger: Die Zeile blendet ein, wenn ein Status da ist, und ein
    // neuer Status blendet über den alten.
    return MotionFade(
      alignment: AlignmentDirectional.centerStart,
      child: text == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Text(
              text,
              key: ValueKey(text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: widget.style,
            ),
    );
  }
}

/// Event „Chat geöffnet“ an die WhatsApp-Bridge (messenger_viewing.go).
const viewingChatEventType = 'com.deltastone.viewing_chat';

/// Wie oft ein offener Chat das Event wiederholt (die Bridge bleibt nach
/// jedem Event 90 Sekunden online und erneuert das Abo alle 10 Minuten).
const viewingChatInterval = Duration(minutes: 3);

final _lastViewing = <String, DateTime>{};

/// Schickt „Chat geöffnet“ in [room], höchstens einmal je [viewingChatInterval]
/// (auch über mehrere offene Ansichten hinweg). Fehler nur ins Log.
Future<void> announceViewingChat(Room room, {DateTime? now}) async {
  final at = now ?? DateTime.now();
  final last = _lastViewing[room.id];
  if (last != null &&
      at.difference(last) < viewingChatInterval - const Duration(seconds: 5)) {
    return;
  }
  _lastViewing[room.id] = at;
  try {
    await room.sendEvent(
      const {},
      type: viewingChatEventType,
      displayPendingEvent: false,
    );
  } catch (e, s) {
    Logs().w('„Chat geöffnet“ nicht gesendet', e, s);
  }
}

/// Wie lange ein „online“ ohne neue Meldung gilt.
const _onlineFresh = Duration(minutes: 10);

/// Die Statuszeile aus den Meldungen der Bridges, null wenn nichts bekannt.
@visibleForTesting
String? personStatusText({
  required L10n l10n,
  required List<CachedPresence> presences,
  required List<String> games,
  required DateTime now,
}) {
  final game = games.firstWhereOrNull((g) => g.isNotEmpty);
  final online = presences.any(
    (p) =>
        p.presence == PresenceType.online &&
        (p.lastActiveTimestamp == null ||
            now.difference(p.lastActiveTimestamp!) < _onlineFresh),
  );
  DateTime? lastSeen;
  for (final p in presences) {
    final DateTime? seen;
    final msg = p.statusMsg ?? '';
    if (msg.startsWith('last_seen:')) {
      final secs = int.tryParse(msg.substring('last_seen:'.length));
      seen = secs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(secs * 1000);
    } else if (_tracksActivity(p.userid)) {
      seen = p.lastActiveTimestamp;
    } else {
      seen = null;
    }
    if (seen != null && (lastSeen == null || seen.isAfter(lastSeen))) {
      lastSeen = seen;
    }
  }
  final parts = [
    if (game != null)
      '🎮 $game'
    else if (online)
      l10n.networkPresenceOnline
    else if (lastSeen != null)
      l10n.networkLastSeen(formatLastSeen(l10n, lastSeen, now)),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Nur bei echten Matrix-Nutzern ist die letzte Aktivität des Status die der
/// Person; bei Bridges die des Ghosts.
bool _tracksActivity(String userId) =>
    ChatNetwork.ofUserId(userId) == ChatNetwork.matrix;

/// „gerade eben“, „vor 5 Min.“, „heute 21:40“, „gestern 21:40“,
/// „12.12. 21:40“, „12.12.2025“.
@visibleForTesting
String formatLastSeen(L10n l10n, DateTime seen, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  final diff = now.difference(seen);
  if (diff < const Duration(minutes: 1)) return l10n.networkLastSeenJustNow;
  if (diff < const Duration(hours: 1)) {
    return l10n.networkLastSeenMinutesAgo(diff.inMinutes);
  }
  final time = '${two(seen.hour)}:${two(seen.minute)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(seen.year, seen.month, seen.day);
  if (day == today) return l10n.networkLastSeenToday(time);
  if (day == today.subtract(const Duration(days: 1))) {
    return l10n.networkLastSeenYesterday(time);
  }
  final (d, m) = (two(seen.day), two(seen.month));
  if (seen.year == now.year) return l10n.networkLastSeenDate(d, m, time);
  return l10n.networkLastSeenDateWithYear(d, m, '${seen.year}');
}
