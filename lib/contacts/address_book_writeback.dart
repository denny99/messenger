import 'package:fluffychat/utils/platform_infos.dart';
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
  var containers = const <ContactContainer>[];
  ContactContainer? target;
  if (entry == null) {
    try {
      containers = await ContactBook.containers();
      target = await ContactBook.preferredContainer(containers);
    } catch (e, s) {
      Logs().w('Konten des Adressbuchs unbekannt', e, s);
    }
  }
  if (!context.mounted) return false;
  final create = entry == null;
  final name = '${addition.givenName} ${addition.familyName}'.trim();
  final givenName = TextEditingController(text: addition.givenName);
  final familyName = TextEditingController(text: addition.familyName);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final theme = Theme.of(context);
        final chosen = target;
        final accountName = create
            ? chosen?.label ?? 'Standardkonto'
            : (entry.containerName.isEmpty
                  ? 'Adressbuch'
                  : entry.containerName);
        final company = create
            ? chosen?.isCompany ?? false
            : isCompanyContainer(entry.containerName, entry.containerType);
        return AlertDialog(
          title: Text(
            create ? 'Im Adressbuch anlegen' : 'Im Adressbuch ergänzen',
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (create) ...[
                    TextField(
                      controller: givenName,
                      autofocus: name.isEmpty,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Vorname',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: familyName,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nachname oder Firma',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (name.isEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Ohne Namen zeigt das Adressbuch die Nummer.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ] else
                    Text('Zum Kontakt „${person.name}“ kommt hinzu:'),
                  const SizedBox(height: 16),
                  if (create && containers.length > 1)
                    DropdownButtonFormField<String>(
                      initialValue: chosen?.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Konto',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final c in containers)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.isDefault ? '${c.label} (Standard)' : c.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) => setState(
                        () => target = containers.firstWhere((c) => c.id == id),
                      ),
                    )
                  else
                    Text(
                      'Konto: $accountName',
                      style: theme.textTheme.bodySmall,
                    ),
                  if (company) ...[
                    const SizedBox(height: 8),
                    Text(
                      '„$accountName“ sieht nach einem Firmenkonto aus. Private '
                      'Chat-Daten landen dann dort.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  for (final phone in addition.phones)
                    _AdditionLine(Icons.phone_outlined, 'Telefon $phone'),
                  for (final email in addition.emails)
                    _AdditionLine(Icons.mail_outline, 'E-Mail $email'),
                  for (final profile in addition.socialProfiles)
                    _AdditionLine(
                      Icons.person_outline,
                      '${profile.service}-Profil ${profile.username}',
                    ),
                  for (final url in addition.urls)
                    _AdditionLine(
                      Icons.link_outlined,
                      url.description ?? 'Link „${url.label}“',
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(create ? 'Anlegen' : 'Ergänzen'),
            ),
          ],
        );
      },
    ),
  );
  final newGiven = givenName.text.trim();
  final newFamily = familyName.text.trim();
  givenName.dispose();
  familyName.dispose();
  if (ok != true) return false;
  try {
    String? contactId;
    var label = person.name;
    if (entry == null) {
      final chosen = target;
      contactId = await ContactBook.createContact(
        addition.withName(newGiven, newFamily),
        containerId: chosen?.id,
      );
      if (chosen != null) await ContactBook.rememberContainer(chosen);
      final typed = '$newGiven $newFamily'.trim();
      if (typed.isNotEmpty) label = typed;
    } else {
      await ContactBook.addToContact(entry.id, addition);
      contactId = entry.id;
    }
    final openId = contactId;
    messenger.showSnackBar(
      SnackBar(
        content: Text(create ? '$label angelegt' : '$label ergänzt'),
        action: PlatformInfos.isMacOS && openId != null
            ? SnackBarAction(
                label: 'In Kontakte öffnen',
                onPressed: () => ContactBook.openContact(openId),
              )
            : null,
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

/// Eine Zeile der Vorschau: Symbol und was eingetragen wird.
class _AdditionLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _AdditionLine(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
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
  ContactContainer? _newContainer;

  @override
  void initState() {
    super.initState();
    final items = [
      for (final person in widget.people)
        if (person.chats.isNotEmpty) (person, addressBookAddition(person)),
    ].where((item) => !item.$2.isEmpty);
    _existing = items.where((i) => i.$1.entry != null).toList();
    _new = items.where((i) => i.$1.entry == null).toList();
    ContactBook.containers()
        .then(ContactBook.preferredContainer)
        .then((c) {
          if (mounted) setState(() => _newContainer = c);
        })
        .catchError((Object e, StackTrace s) {
          Logs().w('Konten des Adressbuchs unbekannt', e, s);
        });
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
    final containerId = _newContainer?.id;
    for (final (person, addition) in todo) {
      try {
        final entry = person.entry;
        if (entry == null) {
          await ContactBook.createContact(addition, containerId: containerId);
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
    if (entry == null) {
      return 'neu in ${_newContainer?.label ?? 'Standardkonto'}';
    }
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
