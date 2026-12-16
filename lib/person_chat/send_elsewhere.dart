import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/mailbox_choice.dart';
import 'package:fluffychat/person_chat/person_chat_list_item.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Messenger (Nachrichten-Menü): eine eigene Nachricht noch einmal über einen
/// anderen Kanal derselben Person senden, etwa wenn die Mail-Bridge „Nicht
/// gesendet“ meldet oder jemand WhatsApp nicht liest.

/// Die anderen Kanäle von [chat], über die [event] noch gehen kann: nur eigene,
/// nicht gelöschte Nachrichten und Sticker; nur beigetretene Räume außer dem
/// eigenen, in denen man schreiben darf.
List<ContactChat> otherChannelsFor(
  PersonChat chat,
  Event event, {
  required String? myUserId,
}) {
  if (myUserId == null || event.senderId != myUserId) return const [];
  if (event.redacted) return const [];
  if (event.type != EventTypes.Message && event.type != EventTypes.Sticker) {
    return const [];
  }
  return [
    for (final c in chat.chats)
      if (c.room.id != event.room.id &&
          c.room.membership == Membership.join &&
          c.room.canSendDefaultMessages)
        c,
  ];
}

/// Was in den anderen Kanal geht: der zuletzt bearbeitete Stand ohne Bezug
/// auf Antworten oder Threads (wie beim Weiterleiten).
Map<String, Object?> contentToSendElsewhere(Event event, Timeline? timeline) {
  final display = timeline == null ? event : event.getDisplayEvent(timeline);
  return display.content.copy()..remove('m.relates_to');
}

/// Fragt nach dem Kanal und sendet [event] dort noch einmal. War [event] gar
/// nicht gesendet (Fehler), verschwindet es danach. [onSent] bekommt den Raum,
/// damit die Eingabe zu ihm wechselt.
Future<void> sendElsewhere(
  BuildContext context, {
  required Event event,
  required Timeline? timeline,
  required List<ContactChat> channels,
  required void Function(Room room) onSent,
}) async {
  if (channels.isEmpty) return;
  final l10n = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final target = await showAdaptiveBottomSheet<ContactChat>(
    context: context,
    isScrollControlled: false,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Text(
              l10n.sendViaTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final c in channels)
            PersonRoomTile(
              c,
              withMailbox: mailboxNeeded(c, channels),
              onTap: () => Navigator.of(context).pop(c),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (target == null) return;
  final content = contentToSendElsewhere(event, timeline);
  final EventId? eventId;
  try {
    eventId = await target.room.sendEvent(content, type: event.type);
  } catch (e, s) {
    Logs().w('Nachricht nicht über den anderen Kanal gesendet', e, s);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.sendViaChannelFailed(target.network.displayName(l10n)),
        ),
      ),
    );
    return;
  }
  if (eventId == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.sendViaChannelFailed(target.network.displayName(l10n)),
        ),
      ),
    );
    return;
  }
  if (event.status.isError) await event.cancelSend();
  onSent(target.room);
  messenger.showSnackBar(
    SnackBar(
      content: Text(l10n.sentViaChannel(target.network.displayName(l10n))),
    ),
  );
}
