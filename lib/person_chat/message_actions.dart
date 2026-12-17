import 'package:collection/collection.dart';
import 'package:fluffychat/claude_inbox/claude_inbox.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/confirm_delete.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/person_chat/share_target_sheet.dart';
import 'package:fluffychat/utils/copy_media.dart';
import 'package:fluffychat/utils/file_description.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/utils/plain_text_body.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

/// Aktionen auf ausgewählten Nachrichten im Personen-Chat, portiert aus
/// FluffyChats ChatController (lib/pages/chat/chat.dart), aber für einen
/// gemischten Verlauf: die Auswahl kann aus mehreren Räumen stammen.
///
/// Der erste Teil ist reine Logik (getestet in
/// test/person_chat/message_actions_test.dart), der zweite führt die Aktionen
/// mit Dialogen aus.

/// Nachrichtenarten, die sich bearbeiten lassen. Medien bleiben außen vor:
/// Bearbeiten schickt eine Textnachricht als Ersatz, aus einem Bild würde
/// sonst ein Text.
const editableMessageTypes = {
  MessageTypes.Text,
  MessageTypes.Notice,
  MessageTypes.Emote,
};

/// Dateiarten, die sich speichern lassen (wie `canSaveSelectedEvent`).
const savableMessageTypes = {
  MessageTypes.Video,
  MessageTypes.Image,
  MessageTypes.Sticker,
  MessageTypes.Audio,
  MessageTypes.File,
};

/// Eigene, gesendete, nicht gelöschte Nachricht, deren Text sich ersetzen
/// lässt, in einem Raum, in dem man schreiben darf.
bool canEditMessage(Event event, String? myUserId) =>
    myUserId != null &&
    event.senderId == myUserId &&
    event.status.isSent &&
    !event.redacted &&
    event.type == EventTypes.Message &&
    editableMessageTypes.contains(event.messageType) &&
    event.room.canSendDefaultMessages;

/// Die jüngste eigene Nachricht, die sich bearbeiten lässt (Pfeil hoch im
/// leeren Eingabefeld), aus [events] in Zeitleisten-Reihenfolge (neueste
/// zuerst). Wie `_editLastSentMessage` nur Textnachrichten.
Event? lastEditableMessage(Iterable<Event> events, String? myUserId) =>
    events.firstWhereOrNull(
      (e) => e.messageType == MessageTypes.Text && canEditMessage(e, myUserId),
    );

/// Was mit einer Auswahl von Nachrichten geht; die Auswahlleiste zeigt nur
/// diese Knöpfe.
class SelectionActions {
  final bool reply;
  final bool edit;
  final bool copy;

  /// Das Bild oder die Datei selbst lässt sich kopieren.
  final bool copyMedia;
  final bool delete;
  final bool forward;
  final bool pin;

  /// Die eine ausgewählte Nachricht ist schon angeheftet: Lösen statt
  /// Anheften.
  final bool pinned;
  final bool save;
  final bool info;
  final bool report;
  final bool sendAgain;

  const SelectionActions({
    this.reply = false,
    this.edit = false,
    this.copy = false,
    this.copyMedia = false,
    this.delete = false,
    this.forward = false,
    this.pin = false,
    this.pinned = false,
    this.save = false,
    this.info = false,
    this.report = false,
    this.sendAgain = false,
  });

  factory SelectionActions.of(List<Event> events, {String? myUserId}) {
    if (events.isEmpty) return const SelectionActions();
    final single = events.length == 1 ? events.single : null;
    final allFailed = events.every((e) => e.status.isError);
    final joined = events.every((e) => e.room.membership == Membership.join);
    final pinRoom = single?.room;
    final canPin =
        single != null &&
        single.status.isSent &&
        !single.redacted &&
        joined &&
        pinRoom!.canChangeStateEvent(EventTypes.RoomPinnedEvents);
    return SelectionActions(
      reply:
          single != null &&
          single.status.isSynced &&
          !single.redacted &&
          single.room.canSendDefaultMessages,
      edit: single != null && canEditMessage(single, myUserId),
      copy: events.any((e) => !e.redacted),
      copyMedia:
          single != null &&
          !single.redacted &&
          canCopyMedia(single.messageType),
      // Gesendetes wird zurückgezogen, Ungesendetes (auch Fehlgeschlagenes)
      // verworfen, wie redactEventsAction und deleteErrorEventsAction.
      delete: events.every(
        (e) =>
            !e.status.isSent ||
            (joined && !e.redacted && (e.canRedact || e.senderId == myUserId)),
      ),
      forward: !allFailed && events.every((e) => !e.redacted),
      pin: canPin,
      pinned: canPin && pinRoom.pinnedEventIds.contains(single.eventId),
      save:
          single != null &&
          !single.redacted &&
          savableMessageTypes.contains(single.messageType),
      info: single != null,
      report: single != null && single.status.isSent && !single.redacted,
      sendAgain: single != null && single.status.isError,
    );
  }
}

/// Eine Nachricht für [buildCopyText]: Zeit, Absender und Text.
typedef CopiedMessage = ({DateTime time, String sender, String body});

/// Text zum Kopieren: eine Nachricht nur mit ihrem Text, mehrere in
/// zeitlicher Reihenfolge mit Absender davor, getrennt durch Leerzeilen
/// (ChatController hängt nur die Texte aneinander; im gemischten Verlauf
/// wäre dann nicht mehr zu sehen, wer was schrieb).
String buildCopyText(Iterable<CopiedMessage> messages) {
  final sorted = messages.sortedBy((m) => m.time);
  if (sorted.length == 1) return sorted.single.body;
  return sorted.map((m) => '${m.sender}: ${m.body}').join('\n\n');
}

/// Setzt [mention] (eine Erwähnung samt Leerzeichen) an der Schreibmarke ein,
/// ohne Schreibmarke ans Ende; vor die Erwähnung kommt ein Leerzeichen, wenn
/// direkt davor Text steht.
TextEditingValue insertMention(TextEditingValue value, String mention) {
  final text = value.text;
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: text.length);
  final before = text.substring(0, selection.start);
  final insert = before.isEmpty || before.endsWith(' ') || before.endsWith('\n')
      ? mention
      : ' $mention';
  return TextEditingValue(
    text: text.replaceRange(selection.start, selection.end, insert),
    selection: TextSelection.collapsed(offset: selection.start + insert.length),
  );
}

// ---------------------------------------------------------------------------
// Aktionen mit Dialogen

String _plainBody(BuildContext context, Event event, Timeline? timeline) =>
    (timeline == null ? event : event.getDisplayEvent(timeline))
        .calcLocalizedPlainText(
          MatrixLocals(L10n.of(context)),
          hideReply: true,
          removeMarkdown: true,
        );

/// Messenger („An Claude“): legt die Nachricht in die Claude-Inbox
/// ([ClaudeInbox]); Claude liest sie über den MCP-Server der Mac-App.
Future<void> sendToClaude(
  BuildContext context,
  Event event,
  Timeline? timeline,
) async {
  final l10n = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final client = event.room.client;
  final item = ClaudeInboxItem.ofEvent(
    event,
    chat: event.room.getDisplayNameWithoutBots(MatrixLocals(l10n)),
    sender: event.senderId == client.userID
        ? l10n.you
        : event.senderFromMemoryOrFallback.calcDisplayname(),
    text: _plainBody(context, event, timeline),
  );
  try {
    await ClaudeInbox.add(client, item);
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.personChatClaudeFailed('$e'))),
    );
    return;
  }
  // Danach Claude öffnen, mit der Nachricht als Auftrag. Ohne Claude-App
  // bleibt sie nur in der Inbox.
  var opened = false;
  try {
    opened = await launchUrl(
      claudeLinkFor(item),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {}
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.personChatClaudeSaved)));
  }
}

/// Ob „Kopieren“ bei [event] das Medium selbst meint: eine Datei ohne
/// Beschriftung hat keinen Text, der sich zu kopieren lohnt.
bool copiesMediaOnly(Event event, Timeline? timeline) =>
    !event.redacted &&
    canCopyMedia(event.messageType) &&
    (timeline == null ? event : event.getDisplayEvent(timeline))
            .fileDescription ==
        null;

/// Kopiert die Auswahl in die Zwischenablage (vgl. copyEventsAction), ein
/// einzelnes Medium ohne Beschriftung als Bild oder Datei.
Future<void> copyMessages(
  BuildContext context,
  List<Event> events,
  Timeline? Function(String roomId) timelineOf,
) async {
  final single = events.length == 1 ? events.single : null;
  if (single != null && copiesMediaOnly(single, timelineOf(single.room.id))) {
    return single.copyMedia(context);
  }
  final l10n = L10n.of(context);
  final text = buildCopyText([
    for (final e in events.where((e) => !e.redacted))
      (
        time: e.originServerTs,
        sender: e.senderId == e.room.client.userID
            ? l10n.you
            : e.senderFromMemoryOrFallback.calcDisplayname(),
        body: _plainBody(context, e, timelineOf(e.room.id)),
      ),
  ]);
  await Clipboard.setData(ClipboardData(text: text));
}

/// Löscht die Auswahl: Gesendetes wird nach Rückfrage zurückgezogen (die
/// Bridges löschen es im Netz, soweit es das erlaubt), Ungesendetes und
/// Fehlgeschlagenes verworfen. Gibt `false` zurück, wenn abgebrochen wurde.
Future<bool> deleteMessages(BuildContext context, List<Event> events) async {
  final sent = events.where((e) => e.status.isSent).toList();
  if (sent.isNotEmpty &&
      !await confirmDeleteMessages(
        context,
        sent.first.room,
        count: sent.length,
      )) {
    return false;
  }
  if (!context.mounted) return false;
  final result = await showFutureLoadingDialog(
    context: context,
    futureWithProgress: (onProgress) async {
      for (final (i, event) in events.indexed) {
        onProgress(i / events.length);
        if (event.status.isSent) {
          await event.redactEvent();
        } else {
          await event.cancelSend();
        }
      }
    },
  );
  return result.error == null;
}

/// Leitet die Auswahl über den Teilen-Dialog weiter (vgl.
/// forwardEventsAction); der Zielraum öffnet sich wieder im Personen-Chat.
Future<void> forwardMessages(
  BuildContext context,
  List<Event> events,
  Timeline? Function(String roomId) timelineOf,
) async {
  Event display(Event e) {
    final timeline = timelineOf(e.room.id);
    return timeline == null ? e : e.getDisplayEvent(timeline);
  }

  final items = [
    for (final e in events.sortedBy((e) => e.originServerTs))
      // Wie upstream (chat.dart): Antworten und Threads nicht mitnehmen.
      ContentShareItem(display(e).content.copy()..remove('m.relates_to')),
  ];
  if (items.isEmpty) return;
  // Messenger (Teilen): dieselbe Auswahl wie beim Teilen aus anderen Apps.
  await showShareTargetSheet(context, items);
}

/// Heftet [event] in seinem Raum an oder löst es (vgl. pinEvent).
Future<void> togglePinMessage(BuildContext context, Event event) async {
  final room = event.room;
  final ids = room.pinnedEventIds;
  if (!ids.remove(event.eventId)) ids.add(event.eventId);
  await showFutureLoadingDialog(
    context: context,
    future: () => room.setPinnedEvents(ids),
  );
}

/// Löst eine angeheftete Nachricht nach Rückfrage (vgl. unpinEvent).
Future<void> unpinMessage(
  BuildContext context,
  Room room,
  String eventId,
) async {
  final l10n = L10n.of(context);
  final response = await showOkCancelAlertDialog(
    context: context,
    title: l10n.unpin,
    message: l10n.confirmEventUnpin,
    okLabel: l10n.unpin,
    cancelLabel: l10n.cancel,
  );
  if (response != OkCancelResult.ok || !context.mounted) return;
  final ids = room.pinnedEventIds..remove(eventId);
  await showFutureLoadingDialog(
    context: context,
    future: () => room.setPinnedEvents(ids),
  );
}

/// Meldet [event] dem Server (vgl. reportEventAction). Gibt `true` zurück,
/// wenn gemeldet wurde.
Future<bool> reportMessage(BuildContext context, Event event) async {
  final l10n = L10n.of(context);
  final scaffoldMessenger = ScaffoldMessenger.of(context);
  final reason = await showTextInputDialog(
    context: context,
    title: l10n.whyDoYouWantToReportThis,
    okLabel: l10n.ok,
    cancelLabel: l10n.cancel,
    hintText: l10n.reason,
  );
  if (reason == null || reason.isEmpty || !context.mounted) return false;
  final result = await showFutureLoadingDialog(
    context: context,
    future: () => event.room.client.reportEvent(
      event.room.id,
      event.eventId,
      reason: reason,
    ),
  );
  if (result.error != null) return false;
  scaffoldMessenger.showSnackBar(
    SnackBar(content: Text(l10n.contentHasBeenReported)),
  );
  return true;
}

/// Schickt eine fehlgeschlagene Nachricht samt fehlgeschlagener
/// Bearbeitungen noch einmal (vgl. sendAgainAction).
void sendMessageAgain(Event event, Timeline? timeline) {
  if (event.status.isError) event.sendAgain();
  if (timeline == null) return;
  for (final edit
      in event
          .aggregatedEvents(timeline, RelationshipTypes.edit)
          .where((e) => e.status.isError)) {
    edit.sendAgain();
  }
}

/// Fragt vor dem Verwerfen einer geänderten Bearbeitung nach (vgl.
/// _cancelEditWithConfirmation). `true`: verwerfen.
Future<bool> confirmDiscardEdit(
  BuildContext context, {
  required String original,
  required String current,
}) async {
  if (current == original) return true;
  final l10n = L10n.of(context);
  final result = await showOkCancelAlertDialog(
    context: context,
    title: l10n.areYouSure,
    message: l10n.discardEdits,
    okLabel: l10n.ok,
    cancelLabel: l10n.cancel,
  );
  return result == OkCancelResult.ok;
}
