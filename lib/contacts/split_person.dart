import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'contact_index.dart';
import 'contact_merges.dart';
import 'contact_widgets.dart';

/// Ob sich an [person] etwas trennen lässt: sie besteht aus mehr als einem
/// Teil (Adressbuch-Eintrag, Chats, Kontakte ohne Chat).
bool canSplitPerson(ContactPerson person) => person.keys.length > 1;

/// Messenger (Trennen): Fenster mit den Teilen einer Person (Adressbuch-
/// Eintrag, jeder Chat, jeder Kontakt ohne Chat). Ein Tipp löst den Teil
/// nach Rückfrage aus der Person; er steht danach für sich und wird nicht
/// mehr automatisch zugeordnet (siehe [ContactMerges.withSplit]). Gilt für
/// falsche Zusammenführungen von Hand wie für automatische.
///
/// Gibt true zurück, wenn etwas getrennt wurde.
Future<bool> showSplitPersonSheet(
  BuildContext context,
  ContactPerson person,
) async {
  final part = await showAdaptiveBottomSheet<_Part>(
    context: context,
    builder: (context) => _SplitSheet(person),
  );
  if (part == null || !context.mounted) return false;
  final confirmed = await showOkCancelAlertDialog(
    context: context,
    title: '${part.label} von ${person.name} trennen?',
    message:
        'Er steht danach für sich und wird ${person.name} nicht mehr '
        'automatisch zugeordnet. Zusammenführen geht jederzeit wieder.',
    okLabel: 'Trennen',
    isDestructive: true,
  );
  if (confirmed != OkCancelResult.ok || !context.mounted) return false;
  final client = Matrix.of(context).client;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ContactMerges.of(
      client,
    ).withSplit(part.key, person.keys).save(client);
  } catch (e, s) {
    Logs().w('Trennung nicht gespeichert', e, s);
    messenger.showSnackBar(
      const SnackBar(content: Text('Ließ sich nicht speichern.')),
    );
    return false;
  }
  // Nicht auf den Sync warten: Chatliste und Chat gleich neu ordnen.
  PersonChats.existing(client)?.rebuild();
  messenger.showSnackBar(
    SnackBar(content: Text('${part.label} von ${person.name} getrennt')),
  );
  return true;
}

/// Ein Teil einer Person mit seinem Schlüssel aus [ContactPerson.keys].
class _Part {
  final String key;
  final String label;
  final String detail;
  final Widget leading;

  const _Part(this.key, this.label, this.detail, this.leading);
}

List<_Part> _partsOf(ContactPerson person) {
  final entry = person.entry;
  final seen = <String>{};
  return [
    if (entry != null)
      _Part(
        'ab:${contactNameKey(entry.displayName)}',
        'Adressbuch-Eintrag',
        entry.displayName,
        const Icon(Icons.contact_page_outlined, size: 28),
      ),
    for (final chat in person.chats)
      if (seen.add(chat.userId))
        _Part(
          chat.userId,
          '${chat.network.label}-Chat',
          chat.room.name.isNotEmpty ? chat.room.name : chat.name,
          NetworkLogo(chat.network, size: 28),
        ),
    for (final contact in person.pending)
      if (seen.add(contact.userId))
        _Part(
          contact.userId,
          '${contact.network.label}-Kontakt',
          contact.name,
          NetworkLogo(contact.network, size: 28),
        ),
  ];
}

class _SplitSheet extends StatelessWidget {
  final ContactPerson person;

  const _SplitSheet(this.person);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: PersonAvatar(person),
            title: Text('Von ${person.name} trennen'),
            subtitle: const Text(
              'Was nicht zu dieser Person gehört, antippen. Es steht danach '
              'für sich.',
            ),
          ),
          const Divider(height: 1),
          for (final part in _partsOf(person))
            ListTile(
              leading: part.leading,
              title: Text(part.label),
              subtitle: Text(
                part.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.link_off_outlined,
                color: theme.colorScheme.error,
              ),
              onTap: () => Navigator.of(context).pop(part),
            ),
        ],
      ),
    );
  }
}
