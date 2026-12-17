import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'message_actions.dart';

/// Springt zu [eventId] in [roomId] im gemischten Verlauf.
typedef JumpToEvent = void Function(String roomId, String eventId);

/// Leiste mit der zuletzt angehefteten Nachricht eines Raums oben im
/// Personen-Chat, wie FluffyChats PinnedEvents (lib/pages/chat/
/// pinned_events.dart), aber ohne ChatController: Tippen springt zur
/// Nachricht (bei mehreren erst Auswahl), die Nadel löst sie.
class PinnedEventsBar extends StatelessWidget {
  final Room room;
  final JumpToEvent onJump;

  const PinnedEventsBar({required this.room, required this.onJump, super.key});

  static String _label(L10n l10n, Event event) => l10n.senderMessage(
    event.senderId == event.room.client.userID
        ? l10n.you
        : event.senderFromMemoryOrFallback.calcCleanDisplayname(),
    // Ohne Mail-HTML und Weiterleitungs-Marke (plain_text_body.dart).
    event
        .calcLocalizedPlainText(
          MatrixLocals(l10n),
          hideReply: true,
          removeMarkdown: true,
        )
        .trim()
        .replaceAll('\n', ' '),
  );

  Future<void> _choose(BuildContext context) async {
    final l10n = L10n.of(context);
    final ids = room.pinnedEventIds;
    if (ids.length == 1) {
      onJump(room.id, ids.single);
      return;
    }
    final result = await showFutureLoadingDialog(
      context: context,
      future: () => Future.wait(ids.map(room.getEventById)),
    );
    final events = result.result?.whereType<Event>().toList();
    if (events == null || events.isEmpty || !context.mounted) return;
    final eventId = await showModalActionPopup<String>(
      context: context,
      title: l10n.pin,
      cancelLabel: l10n.cancel,
      actions: [
        for (final event in events.reversed)
          AdaptiveModalAction(
            value: event.eventId,
            icon: const Icon(Icons.push_pin_outlined),
            label: _label(l10n, event),
          ),
      ],
    );
    if (eventId != null) onJump(room.id, eventId);
  }

  /// Messenger (Bewegung): die Leiste klappt auf und zu, statt zu springen.
  @override
  Widget build(BuildContext context) {
    final ids = room.pinnedEventIds;
    return MotionReveal(child: ids.isEmpty ? null : _bar(context, ids));
  }

  Widget _bar(BuildContext context, List<EventId> ids) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final lastId = ids.last;
    // Messenger (Bewegung): eine andere angeheftete Nachricht blendet über,
    // ebenso „Lädt …“ zum Text und die Zahl.
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: MotionSwitcher(
        scale: 1,
        child: FutureBuilder<Event?>(
          key: ValueKey('${room.id}|$lastId|${ids.length}'),
          future: room.getEventById(lastId),
          builder: (context, snapshot) {
            final event = snapshot.data;
            return InkWell(
              onTap: () => _choose(context),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    IconButton(
                      iconSize: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                      icon: const Icon(Icons.push_pin),
                      tooltip: l10n.unpin,
                      onPressed:
                          room.canChangeStateEvent(EventTypes.RoomPinnedEvents)
                          ? () => unpinMessage(context, room, lastId)
                          : null,
                    ),
                    Expanded(
                      child: MotionSwitcher(
                        scale: 1,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          // Wie upstream (pinned_events.dart): nicht ewig
                          // „Lädt …“, wenn das Event nicht zu holen ist.
                          event == null
                              ? snapshot.connectionState == ConnectionState.done
                                    ? l10n.oopsSomethingWentWrong
                                    : l10n.loadingPleaseWait
                              : _label(l10n, event),
                          key: ValueKey(
                            snapshot.connectionState == ConnectionState.done ||
                                event != null,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                    if (ids.length > 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '${ids.length}',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
