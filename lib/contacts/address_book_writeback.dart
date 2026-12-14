import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'contact_book.dart';
import 'contact_index.dart';
import 'contact_widgets.dart';

/// Schreibt die Chats einer Person ins Apple-Adressbuch: Nummer, Profile je
/// Netz und den Link „Messenger“, der den Chat in dieser App öffnet.
///
/// Wozu: Was im Adressbuch steht, verbindet die App beim nächsten Lesen von
/// selbst mit dem Chat, und über iCloud gilt das auf allen Geräten. Vorher
/// zeigt ein Dialog genau, was wohin geht; geschrieben wird nur nach
/// Bestätigung, und nur hinzufügend. Liefert true, wenn geschrieben wurde.
Future<bool> writePersonToAddressBook(
  BuildContext context,
  ContactPerson person,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final addition = addressBookAddition(person);
  final entry = person.entry;
  if (addition.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Im Adressbuch steht schon alles.')),
    );
    return false;
  }
  var account = entry?.containerName ?? '';
  var type = entry?.containerType ?? '';
  if (entry == null) {
    try {
      (name: account, type: type) = await ContactBook.defaultContainer();
    } catch (e, s) {
      Logs().w('Standardkonto unbekannt', e, s);
    }
  }
  if (!context.mounted) return false;
  final create = entry == null;
  final ok = await showAdaptiveDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog.adaptive(
        title: Text(
          create ? 'Im Adressbuch anlegen' : 'Im Adressbuch ergänzen',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (create)
                Text(
                  'Neuer Kontakt „${'${addition.givenName} '
                      '${addition.familyName}'.trim()}“',
                ),
              Text(
                account.isEmpty
                    ? (create ? 'Im Standardkonto' : 'Konto unbekannt')
                    : 'Konto: $account',
                style: theme.textTheme.bodySmall,
              ),
              if (isCompanyContainer(account, type)) ...[
                const SizedBox(height: 8),
                Text(
                  'Liegt im Konto $account; private Chat-Daten dort wirklich '
                  '${create ? 'anlegen' : 'ergänzen'}?',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              for (final line in addition.describe())
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $line'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(create ? 'Anlegen' : 'Ergänzen'),
          ),
        ],
      );
    },
  );
  if (ok != true) return false;
  try {
    if (entry == null) {
      await ContactBook.createContact(addition);
    } else {
      await ContactBook.addToContact(entry.id, addition);
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          create ? '${person.name} angelegt' : '${person.name} ergänzt',
        ),
      ),
    );
    return true;
  } catch (e, s) {
    Logs().w('Adressbuch nicht beschreibbar', e, s);
    messenger.showSnackBar(
      const SnackBar(content: Text('Das Adressbuch ließ sich nicht ändern.')),
    );
    return false;
  }
}

/// „Alle ins Adressbuch übernehmen“: alle Personen mit Chats, denen im
/// Adressbuch etwas fehlt, mit Häkchen. Vorausgewählt sind nur bestehende
/// Kontakte außerhalb von Firmenkonten; neue Kontakte anzulegen muss man
/// ausdrücklich ankreuzen, sonst landen alle Discord-Bekannten im Telefon.
/// Schließt mit true, wenn etwas geschrieben wurde.
class AddressBookBulkSheet extends StatefulWidget {
  final List<ContactPerson> people;

  const AddressBookBulkSheet(this.people, {super.key});

  @override
  State<AddressBookBulkSheet> createState() => _AddressBookBulkSheetState();
}

class _AddressBookBulkSheetState extends State<AddressBookBulkSheet> {
  late final List<(ContactPerson, ContactAddition)> _existing;
  late final List<(ContactPerson, ContactAddition)> _new;
  final Set<ContactPerson> _selected = {};
  int? _done;

  @override
  void initState() {
    super.initState();
    final items = [
      for (final person in widget.people)
        if (person.chats.isNotEmpty) (person, addressBookAddition(person)),
    ].where((item) => !item.$2.isEmpty);
    _existing = items.where((i) => i.$1.entry != null).toList();
    _new = items.where((i) => i.$1.entry == null).toList();
    _selected.addAll(
      _existing
          .where(
            (i) => !isCompanyContainer(
              i.$1.entry!.containerName,
              i.$1.entry!.containerType,
            ),
          )
          .map((i) => i.$1),
    );
  }

  Future<void> _run() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final todo = [
      ..._existing,
      ..._new,
    ].where((i) => _selected.contains(i.$1)).toList();
    var added = 0, created = 0, failed = 0;
    setState(() => _done = 0);
    for (final (person, addition) in todo) {
      try {
        final entry = person.entry;
        if (entry == null) {
          await ContactBook.createContact(addition);
          created++;
        } else {
          await ContactBook.addToContact(entry.id, addition);
          added++;
        }
      } catch (e, s) {
        Logs().w('Adressbuch: ${person.name} nicht geschrieben', e, s);
        failed++;
      }
      if (mounted) setState(() => _done = _done! + 1);
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$added ergänzt, $created angelegt'
          '${failed > 0 ? ', $failed fehlgeschlagen' : ''}',
        ),
      ),
    );
    navigator.pop(added + created > 0);
  }

  List<Widget> _section(
    String title,
    List<(ContactPerson, ContactAddition)> items,
  ) {
    if (items.isEmpty) return const [];
    final theme = Theme.of(context);
    final all = items.every((i) => _selected.contains(i.$1));
    return [
      ListTile(
        title: Text(
          '$title (${items.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        trailing: TextButton(
          onPressed: _done != null
              ? null
              : () => setState(() {
                  final people = items.map((i) => i.$1);
                  all ? _selected.removeAll(people) : _selected.addAll(people);
                }),
          child: Text(all ? 'Keine' : 'Alle'),
        ),
      ),
      for (final (person, addition) in items)
        CheckboxListTile(
          value: _selected.contains(person),
          onChanged: _done != null
              ? null
              : (on) => setState(
                  () => on == true
                      ? _selected.add(person)
                      : _selected.remove(person),
                ),
          secondary: PersonAvatar(person),
          title: Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [_accountLabel(person), addition.describe().join(', ')].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];
  }

  String _accountLabel(ContactPerson person) {
    final entry = person.entry;
    if (entry == null) return 'neu im Standardkonto';
    final name = entry.containerName.isEmpty
        ? 'Adressbuch'
        : entry.containerName;
    return isCompanyContainer(entry.containerName, entry.containerType)
        ? '$name (Firmenkonto?)'
        : name;
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    final count = _selected.length;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const Center(child: CloseButton()),
        title: const Text('Alle ins Adressbuch übernehmen'),
      ),
      body: _existing.isEmpty && _new.isEmpty
          ? const Center(child: Text('Im Adressbuch steht schon alles.'))
          : ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    'Nur hinzufügen: Nummern, Profile und der Link '
                    '„Messenger“ kommen dazu, nichts wird gelöscht oder '
                    'überschrieben.',
                  ),
                ),
                ..._section('Ergänzen', _existing),
                ..._section('Neu anlegen', _new),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: done != null
              ? LinearProgressIndicator(value: count == 0 ? null : done / count)
              : FilledButton(
                  onPressed: count == 0 ? null : _run,
                  child: Text('$count übernehmen'),
                ),
        ),
      ),
    );
  }
}
