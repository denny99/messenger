import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'scheduled_messages.dart';

/// „Später senden“ im Personen-Chat: plant Textnachrichten als verzögerte
/// Events auf dem eigenen Synapse (MSC4140), zeigt die geplanten eines
/// Chats in einer Leiste und schickt sie auf Wunsch sofort oder bricht sie
/// ab. Reine Logik in scheduled_messages.dart.

/// Zählt hoch, sobald eine Nachricht geplant, gesendet oder abgebrochen
/// wurde: die Leisten laden dann neu.
final scheduledMessagesChanged = ValueNotifier<int>(0);

/// Server-Aufrufe und lokale Texte eines Kontos.
class ScheduledMessagesService {
  final Client client;
  final SharedPreferences store;

  ScheduledMessagesService(this.client, this.store);

  String get _key => scheduledMessagesStoreKey(client.userID ?? '');

  Map<String, ScheduledMessage> _local() =>
      decodeScheduledMessages(store.getString(_key));

  Future<void> _saveLocal(Map<String, ScheduledMessage> messages) =>
      messages.isEmpty
      ? store.remove(_key)
      : store.setString(_key, encodeScheduledMessages(messages));

  /// Plant [content] (`m.room.message`) für [sendAt] in [room]; in
  /// verschlüsselten Räumen wird wie in `Room.sendEvent` vorher
  /// verschlüsselt, der Server hält nur das Chiffrat. Gibt die
  /// Verzögerungs-ID zurück.
  Future<String> schedule(
    Room room,
    Map<String, Object?> content, {
    required L10n l10n,
    required String text,
    required DateTime sendAt,
    String? replyToEventId,
  }) async {
    if (room.encrypted && !client.encryptionEnabled) {
      throw Exception(l10n.scheduledEncryptionNotReady);
    }
    final payload = room.encrypted
        ? await client.encryption!.encryptGroupMessagePayload(
            room.id,
            content,
            type: EventTypes.Message,
          )
        : content;
    final type = payload.containsKey('ciphertext')
        ? EventTypes.Encrypted
        : EventTypes.Message;
    final delay = delayUntil(sendAt, DateTime.now());
    final response = await client.request(
      RequestType.PUT,
      scheduledSendPath(room.id, type, client.generateUniqueTransactionId()),
      data: payload,
      query: scheduledSendQuery(delay),
    );
    final delayId = response['delay_id'];
    if (delayId is! String) {
      throw Exception(l10n.scheduledNotAccepted);
    }
    final local = _local();
    local[delayId] = ScheduledMessage(
      delayId: delayId,
      roomId: room.id,
      text: text,
      sendAt: sendAt,
      replyToEventId: replyToEventId,
    );
    await _saveLocal(local);
    scheduledMessagesChanged.value++;
    return delayId;
  }

  /// Geplante Nachrichten in [roomIds], früheste zuerst; räumt dabei
  /// lokale Texte auf, die der Server nicht mehr kennt.
  Future<List<ScheduledMessage>> load(Set<String> roomIds) async {
    final response = await client.request(RequestType.GET, delayedEventsPath);
    final local = _local();
    final merged = mergeScheduledMessages(
      server: parseDelayedEvents(response),
      local: local,
      roomIds: roomIds,
      now: DateTime.now(),
    );
    if (merged.staleDelayIds.isNotEmpty) {
      local.removeWhere((id, _) => merged.staleDelayIds.contains(id));
      await _saveLocal(local);
    }
    return merged.messages;
  }

  /// Schickt [delayId] sofort oder bricht es ab.
  Future<void> act(String delayId, DelayedEventAction action) async {
    await client.request(
      RequestType.POST,
      delayedEventActionPath(delayId, action),
      data: const <String, Object?>{},
    );
    final local = _local()..remove(delayId);
    await _saveLocal(local);
    scheduledMessagesChanged.value++;
  }
}

/// Menü am Senden-Knopf (lange drücken, Rechtsklick): Schnellwahl oder
/// eigenes Datum mit Uhrzeit. `null` heißt abgebrochen.
Future<DateTime?> showScheduleMenu(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null) return pickScheduleDateTime(context);
  final position = RelativeRect.fromRect(
    Rect.fromPoints(
      box.localToGlobal(Offset.zero, ancestor: overlay),
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
    ),
    Offset.zero & overlay.size,
  );
  final l10n = L10n.of(context);
  final now = DateTime.now();
  const custom = 'custom';
  final presets = schedulePresets(now);
  final choice = await showMenu<Object>(
    context: context,
    position: position,
    items: [
      PopupMenuItem<Object>(
        enabled: false,
        child: Text(l10n.scheduledSendLater),
      ),
      for (final preset in presets)
        PopupMenuItem<Object>(
          value: preset,
          child: ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: Text(preset.label(l10n)),
            subtitle: Text(formatScheduleTime(l10n, preset.sendAt, now)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      PopupMenuItem<Object>(
        value: custom,
        child: ListTile(
          leading: const Icon(Icons.edit_calendar_outlined),
          title: Text(l10n.scheduledPickDateTime),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    ],
  );
  if (!context.mounted) return null;
  if (choice is SchedulePreset) return choice.sendAt;
  if (choice == custom) return pickScheduleDateTime(context);
  return null;
}

/// Datum, dann Uhrzeit wählen; prüft die Zeit und fragt bei einer
/// ungültigen erneut.
Future<DateTime?> pickScheduleDateTime(BuildContext context) async {
  final l10n = L10n.of(context);
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: now,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(maxScheduleDelay),
    helpText: l10n.scheduledPickDay,
    cancelText: l10n.cancel,
    confirmText: l10n.next,
  );
  if (date == null || !context.mounted) return null;
  final inOneHour = now.add(const Duration(hours: 1));
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: inOneHour.hour, minute: inOneHour.minute),
    helpText: l10n.scheduledPickTime,
    cancelText: l10n.cancel,
    confirmText: l10n.scheduledConfirm,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  if (time == null || !context.mounted) return null;
  final sendAt = combineDateAndTime(date, time.hour, time.minute);
  final problem = validateScheduleTime(l10n, sendAt, DateTime.now());
  if (problem != null) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(problem)));
    return null;
  }
  return sendAt;
}

/// Plant [text] für [sendAt] in [room] (mit Antwort/Thread) und meldet das
/// Ergebnis als Snackbar. `true`, wenn die Nachricht geplant ist.
Future<bool> scheduleTextMessage(
  BuildContext context, {
  required Room room,
  required String text,
  required DateTime sendAt,
  Event? replyTo,
  String? threadRootEventId,
  String? threadLastEventId,
}) async {
  final l10n = L10n.of(context);
  final problem = validateScheduleTime(l10n, sendAt, DateTime.now());
  final messenger = ScaffoldMessenger.of(context);
  if (problem != null) {
    messenger.showSnackBar(SnackBar(content: Text(problem)));
    return false;
  }
  final service = ScheduledMessagesService(
    room.client,
    Matrix.of(context).store,
  );
  final content = buildScheduledTextContent(
    text,
    replyToEventId: replyTo?.eventId,
    replyToSenderId: replyTo?.senderId == room.client.userID
        ? null
        : replyTo?.senderId,
    threadRootEventId: threadRootEventId,
    threadLastEventId: threadLastEventId,
  );
  try {
    await service.schedule(
      room,
      content,
      l10n: l10n,
      text: text,
      sendAt: sendAt,
      replyToEventId: replyTo?.eventId,
    );
  } catch (e, s) {
    Logs().w('Nachricht nicht geplant', e, s);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          e is MatrixException && e.errcode == 'M_FORBIDDEN'
              ? l10n.scheduledNotAllowed
              : l10n.scheduledFailed('$e'),
        ),
      ),
    );
    return false;
  }
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        l10n.scheduledFor(formatScheduleTime(l10n, sendAt, DateTime.now())),
      ),
    ),
  );
  return true;
}

/// Leiste über dem Verlauf: „N geplante Nachrichten“; Tippen öffnet die
/// Liste mit „Jetzt senden“ und „Abbrechen“. Unsichtbar, wenn nichts
/// geplant ist oder der Server keine verzögerten Events kann.
class ScheduledMessagesBar extends StatefulWidget {
  /// Räume des Chats (alle Kanäle der Person, ggf. aus mehreren Konten).
  final List<Room> rooms;

  const ScheduledMessagesBar({required this.rooms, super.key});

  @override
  State<ScheduledMessagesBar> createState() => _ScheduledMessagesBarState();
}

class _ScheduledMessagesBarState extends State<ScheduledMessagesBar> {
  List<(ScheduledMessagesService, ScheduledMessage)> _messages = const [];
  Timer? _nextDue;
  int _loading = 0;

  Set<String> get _roomIds => {for (final r in widget.rooms) r.id};

  @override
  void initState() {
    super.initState();
    scheduledMessagesChanged.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(ScheduledMessagesBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = {for (final r in oldWidget.rooms) r.id};
    if (!const SetEquality<String>().equals(old, _roomIds)) _load();
  }

  @override
  void dispose() {
    scheduledMessagesChanged.removeListener(_load);
    _nextDue?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final run = ++_loading;
    final store = Matrix.of(context).store;
    final roomIds = _roomIds;
    final clients = {for (final r in widget.rooms) r.client};
    final result = <(ScheduledMessagesService, ScheduledMessage)>[];
    for (final client in clients) {
      final service = ScheduledMessagesService(client, store);
      try {
        for (final m in await service.load(roomIds)) {
          result.add((service, m));
        }
      } catch (e) {
        // Server ohne MSC4140 oder offline: Leiste bleibt leer.
        Logs().v('Geplante Nachrichten nicht geladen', e);
      }
    }
    if (!mounted || run != _loading) return;
    result.sort((a, b) => a.$2.sendAt.compareTo(b.$2.sendAt));
    setState(() => _messages = result);
    // Nach der nächsten Sendezeit neu laden, damit Gesendetes verschwindet.
    _nextDue?.cancel();
    if (result.isNotEmpty) {
      var wait = result.first.$2.sendAt.difference(DateTime.now());
      if (wait.isNegative) wait = Duration.zero;
      if (wait > const Duration(hours: 12)) wait = const Duration(hours: 12);
      _nextDue = Timer(wait + const Duration(seconds: 3), _load);
    }
  }

  /// Messenger (Bewegung): die Leiste klappt auf und zu, statt zu springen.
  @override
  Widget build(BuildContext context) =>
      MotionReveal(child: _messages.isEmpty ? null : _bar(context));

  Widget _bar(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final count = _messages.length;
    final next = formatScheduleTime(
      l10n,
      _messages.first.$2.sendAt,
      DateTime.now(),
    );
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (_) => _ScheduledMessagesSheet(messages: _messages),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.schedule_send_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.scheduledCount(count),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Text(
                l10n.scheduledNext(next),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liste der geplanten Nachrichten mit „Jetzt senden“ und „Abbrechen“.
class _ScheduledMessagesSheet extends StatefulWidget {
  final List<(ScheduledMessagesService, ScheduledMessage)> messages;

  const _ScheduledMessagesSheet({required this.messages});

  @override
  State<_ScheduledMessagesSheet> createState() =>
      _ScheduledMessagesSheetState();
}

class _ScheduledMessagesSheetState extends State<_ScheduledMessagesSheet> {
  late final _messages = List.of(widget.messages);
  final _busy = <String>{};

  Future<void> _act(
    ScheduledMessagesService service,
    ScheduledMessage message,
    DelayedEventAction action,
  ) async {
    final l10n = L10n.of(context);
    if (action == DelayedEventAction.cancel) {
      final ok = await showOkCancelAlertDialog(
        context: context,
        title: l10n.scheduledCancelTitle,
        message: _textOf(l10n, message),
        okLabel: l10n.cancel,
        cancelLabel: l10n.scheduledKeep,
        isDestructive: true,
      );
      if (ok != OkCancelResult.ok || !mounted) return;
    }
    setState(() => _busy.add(message.delayId));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await service.act(message.delayId, action);
      if (!mounted) return;
      setState(() => _messages.removeWhere((m) => m.$2 == message));
      if (_messages.isEmpty) Navigator.of(context).pop();
    } catch (e, s) {
      Logs().w('Geplante Nachricht: ${action.name} fehlgeschlagen', e, s);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            action == DelayedEventAction.send
                ? l10n.scheduledNotSent('$e')
                : l10n.scheduledNotCancelled('$e'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(message.delayId));
    }
  }

  /// Der Text oder, wenn ihn nur ein anderes Gerät kennt, ein Platzhalter.
  static String _textOf(L10n l10n, ScheduledMessage message) =>
      message.textKnown ? message.text : l10n.scheduledEncryptedElsewhere;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final now = DateTime.now();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l10n.scheduledTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final (service, message) in _messages)
              ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: Text(
                  _textOf(l10n, message),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: message.textKnown
                      ? null
                      : const TextStyle(fontStyle: FontStyle.italic),
                ),
                subtitle: Text(formatScheduleTime(l10n, message.sendAt, now)),
                // Messenger (Bewegung): Knöpfe und Kreisel blenden über.
                trailing: MotionSwitcher(
                  scale: 0.8,
                  child: _busy.contains(message.delayId)
                      ? const SizedBox.square(
                          key: ValueKey('busy'),
                          dimension: 24,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        )
                      : Row(
                          key: const ValueKey('actions'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: l10n.scheduledSendNow,
                              icon: const Icon(Icons.send_outlined),
                              onPressed: () => _act(
                                service,
                                message,
                                DelayedEventAction.send,
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.cancel,
                              icon: const Icon(
                                Icons.cancel_schedule_send_outlined,
                              ),
                              onPressed: () => _act(
                                service,
                                message,
                                DelayedEventAction.cancel,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
