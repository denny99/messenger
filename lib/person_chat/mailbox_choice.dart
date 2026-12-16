// Messenger (Mail-Chat): von welchem eigenen Postfach eine Mail geht.
//
// Ein Mail-Chat ist ein Raum der Mail-Bridge (matrimail) für einen Kontakt
// und gehört zu genau einem Postfach ([mailboxOfRoom]). Mit mehreren
// Postfächern zeigt die Eingabe neben dem Kanal einen Postfach-Knopf: Er
// wechselt in den Mail-Chat desselben Kontakts beim anderen Postfach (oder
// legt ihn an). Eine Antwort geht immer von dem Postfach, an das die
// Ursprungs-Mail ging; dann zeigt der Knopf es nur.

import 'package:collection/collection.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/email_compose.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

bool _sameAddress(String? a, String? b) =>
    a != null && b != null && a.toLowerCase() == b.toLowerCase();

/// Was der Postfach-Knopf zeigt.
class MailboxChoice {
  /// Das Postfach des Kanals (bei einer Antwort das der Ursprungs-Mail);
  /// null, wenn die Bridge-Info es nicht nennt.
  final String? current;

  /// Alle eigenen Postfächer (Adressen).
  final List<String> mailboxes;

  /// Antwort auf eine Mail: das Postfach steht fest, nichts zu wählen.
  final bool locked;

  const MailboxChoice({
    required this.current,
    required this.mailboxes,
    this.locked = false,
  });

  bool isCurrent(String mailbox) => _sameAddress(mailbox, current);

  /// Text auf dem Knopf: kurz, solange er eindeutig bleibt.
  String label(L10n l10n) {
    final current = this.current;
    return current == null
        ? l10n.personChatMailbox
        : mailboxShortLabel(current, mailboxes);
  }

  /// Tooltip mit der ganzen Adresse.
  String tooltip(L10n l10n) {
    final current = this.current;
    if (current == null) return l10n.contactsEmailSendFrom;
    return locked
        ? l10n.personChatMailboxReplyTooltip(current)
        : l10n.personChatMailboxTooltip(current);
  }
}

/// Der Postfach-Knopf für den Kanal [room]; null = keiner (kein Mail-Kanal,
/// Postfächer noch nicht geladen oder nur eins). Mit [replyTo] steht das
/// Postfach fest: das des Raums der Ursprungs-Mail.
MailboxChoice? mailboxChoiceFor({
  required Room room,
  required bool mail,
  Event? replyTo,
  List<String>? mailboxes,
}) {
  if (!mail || mailboxes == null || mailboxes.length < 2) return null;
  final current = mailboxOfRoom(replyTo?.room ?? room);
  if (replyTo != null && current == null) return null;
  return MailboxChoice(
    current: current,
    mailboxes: mailboxes,
    locked: replyTo != null,
  );
}

/// Der Local-Part von [mailbox], wenn kein anderes Postfach in [all]
/// denselben hat, sonst die ganze Adresse.
String mailboxShortLabel(String mailbox, Iterable<String> all) {
  final at = mailbox.indexOf('@');
  if (at <= 0) return mailbox;
  final local = mailbox.substring(0, at);
  final clash = all.any(
    (m) =>
        !_sameAddress(m, mailbox) &&
        m.toLowerCase().startsWith('${local.toLowerCase()}@'),
  );
  return clash ? mailbox : local;
}

/// Der Mail-Raum unter [rooms] (Räume einer Person), der zu [mailbox]
/// gehört: am liebsten der mit demselben Kontakt [contact], sonst ein
/// Kontakt-Raum, sonst irgendeiner. Null, wenn es beim Postfach noch keinen
/// gibt.
Room? mailRoomForMailbox(
  Iterable<Room> rooms,
  String mailbox, {
  String? contact,
}) {
  final candidates = [
    for (final room in rooms)
      if (_sameAddress(mailboxOfRoom(room), mailbox)) room,
  ];
  return candidates.firstWhereOrNull(
        (r) => _sameAddress(mailContactOfRoom(r), contact),
      ) ??
      candidates.firstWhereOrNull((r) => mailContactOfRoom(r) != null) ??
      candidates.firstOrNull;
}

/// Hinweis im leeren Eingabefeld eines Mail-Kanals: eine Antwort braucht
/// keinen Betreff, eine neue Mail nimmt die erste Zeile. Das Postfach steht
/// auf dem Knopf daneben (im Hinweis würde es auf dem Handy den Rest
/// abschneiden).
String mailComposerHint(L10n l10n, {required bool reply}) =>
    reply ? l10n.personChatMailReplyHint : l10n.personChatNewMailHint;

/// Zeile unter dem Netz eines Kanals: der Raumname [name], bei einem
/// Mail-Raum die Adresse des Gegenübers. Das eigene Postfach steht nur,
/// wenn [withMailbox] (zwei Räume desselben Kontakts, siehe
/// [mailboxNeeded]); sonst zeigt es der Postfach-Knopf in der Eingabe.
String roomSubtitle(
  L10n l10n,
  Room room,
  String name, {
  bool withMailbox = false,
}) {
  final contact = mailContactOfRoom(room) ?? name;
  final mailbox = withMailbox ? mailboxOfRoom(room) : null;
  if (mailContactOfRoom(room) == null && mailbox == null) return name;
  return mailbox == null
      ? contact
      : l10n.personChatMailRoomSubtitle(contact, mailbox);
}

/// Ob [chat] neben einem anderen Mail-Raum desselben Kontakts in [all]
/// steht (bei einem anderen eigenen Postfach): Nur dann braucht seine
/// Zeile das Postfach, um die beiden auseinanderzuhalten.
bool mailboxNeeded(ContactChat chat, Iterable<ContactChat> all) {
  final contact = mailContactOfRoom(chat.room);
  if (contact == null) return false;
  return all.any(
    (c) =>
        c.room.id != chat.room.id &&
        _sameAddress(mailContactOfRoom(c.room), contact),
  );
}

/// Die Kanäle einer Person für die Kanal-Wahl: Mail-Räume desselben
/// Kontakts bei verschiedenen eigenen Postfächern werden ein Eintrag, das
/// Postfach wählt der Postfach-Knopf. Reihenfolge wie in [chats].
List<List<ContactChat>> channelGroups(Iterable<ContactChat> chats) {
  final groups = <String, List<ContactChat>>{};
  for (final c in chats) {
    final contact = mailContactOfRoom(c.room)?.toLowerCase();
    groups
        .putIfAbsent(contact == null ? c.room.id : 'mail:$contact', () => [])
        .add(c);
  }
  return groups.values.toList();
}

/// Welcher Raum einer [group] gemeint ist: der offene ([current]), wenn er
/// dazugehört, sonst der mit der neuesten Nachricht.
ContactChat channelOfGroup(List<ContactChat> group, {String? current}) =>
    group.firstWhereOrNull((c) => c.room.id == current) ??
    group.reduce(
      (a, b) =>
          b.room.latestEventReceivedTime.isAfter(a.room.latestEventReceivedTime)
          ? b
          : a,
    );

/// Der Postfach-Knopf in der Eingabe, im Stil des Kanal-Knopfs. Gesperrt
/// ([MailboxChoice.locked]) zeigt er das Postfach nur.
class MailboxButton extends StatelessWidget {
  final MailboxChoice choice;
  final double height;
  final VoidCallback onPressed;

  /// Das Fenster mit den Postfächern ist offen (▴ statt ▾).
  final bool open;

  const MailboxButton({
    required this.choice,
    required this.height,
    required this.onPressed,
    this.open = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final locked = choice.locked;
    final color = locked ? theme.colorScheme.onSurfaceVariant : null;
    return Tooltip(
      message: choice.tooltip(l10n),
      child: InkWell(
        borderRadius: BorderRadius.circular(height / 2),
        onTap: locked ? null : onPressed,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: 8, end: locked ? 8 : 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  locked ? Icons.reply : Icons.alternate_email,
                  size: 22,
                  color: color,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    choice.label(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
                // ▾ zu, ▴ offen: dreht sich wie am Kanal-Knopf.
                if (!locked)
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: Motion.of(context, Motion.fast),
                    curve: Motion.curve,
                    child: const Icon(Icons.arrow_drop_down, size: 18),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
