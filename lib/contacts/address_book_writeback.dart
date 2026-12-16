import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/motion.dart';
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
  final l10n = L10n.of(context);
  final addition = addressBookAddition(person);
  final entry = person.entry;
  if (addition.isEmpty) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.addressBookNothingMissing)),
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
            ? chosen?.label(l10n) ?? l10n.addressBookDefaultAccount
            : (entry.containerName.isEmpty
                  ? l10n.contactsAddressBook
                  : entry.containerName);
        final company = create
            ? chosen?.isCompany ?? false
            : isCompanyContainer(entry.containerName, entry.containerType);
        return AlertDialog(
          title: Text(
            create
                ? l10n.contactsAddToAddressBook
                : l10n.contactsUpdateInAddressBook,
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
                      decoration: InputDecoration(
                        labelText: l10n.addressBookFirstName,
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: familyName,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: l10n.addressBookLastNameOrCompany,
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (name.isEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.addressBookNoNameHint,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ] else
                    Text(l10n.addressBookAddsToContact(person.name)),
                  const SizedBox(height: 16),
                  if (create && containers.length > 1)
                    DropdownButtonFormField<String>(
                      initialValue: chosen?.id,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.account,
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final c in containers)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.isDefault
                                  ? l10n.addressBookAccountDefault(
                                      c.label(l10n),
                                    )
                                  : c.label(l10n),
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
                      l10n.addressBookAccountLine(accountName),
                      style: theme.textTheme.bodySmall,
                    ),
                  if (company) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.addressBookCompanyWarning(accountName),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  for (final phone in addition.phones)
                    _AdditionLine(
                      Icons.phone_outlined,
                      l10n.addressBookPhoneLine(phone),
                    ),
                  for (final email in addition.emails)
                    _AdditionLine(
                      Icons.mail_outline,
                      l10n.addressBookEmailLine(email),
                    ),
                  for (final profile in addition.socialProfiles)
                    _AdditionLine(
                      Icons.person_outline,
                      l10n.addressBookProfileLine(
                        profile.service,
                        profile.username,
                      ),
                    ),
                  for (final url in addition.urls)
                    _AdditionLine(
                      Icons.link_outlined,
                      url.description ?? l10n.addressBookLinkLine(url.label),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                create ? l10n.addressBookCreate : l10n.addressBookAdd,
              ),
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
        content: Text(
          create
              ? l10n.addressBookCreated(label)
              : l10n.addressBookUpdated(label),
        ),
        action: PlatformInfos.isMacOS && openId != null
            ? SnackBarAction(
                label: l10n.addressBookOpenInContacts,
                onPressed: () => ContactBook.openContact(openId),
              )
            : null,
        // Mit Aktion bliebe die SnackBar sonst für immer stehen.
        persist: false,
      ),
    );
    return true;
  } catch (e, s) {
    Logs().w('Adressbuch nicht beschreibbar', e, s);
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.addressBookWriteFailed)),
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
    final l10n = L10n.of(context);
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
          // Gelesen wird einmal am Ende (Seite Kontakte), nicht je Person.
          await ContactBook.createContact(
            addition,
            containerId: containerId,
            reload: false,
          );
          created++;
        } else {
          await ContactBook.addToContact(entry.id, addition, reload: false);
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
          failed > 0
              ? l10n.addressBookBulkResultFailed(added, created, failed)
              : l10n.addressBookBulkResult(added, created),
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
    final l10n = L10n.of(context);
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
          child: Text(all ? l10n.addressBookSelectNone : l10n.all),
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
            [
              _accountLabel(l10n, person),
              addition.describe(l10n).join(', '),
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];
  }

  String _accountLabel(L10n l10n, ContactPerson person) {
    final entry = person.entry;
    if (entry == null) {
      return l10n.addressBookNewIn(
        _newContainer?.label(l10n) ?? l10n.addressBookDefaultAccount,
      );
    }
    final name = entry.containerName.isEmpty
        ? l10n.contactsAddressBook
        : entry.containerName;
    return isCompanyContainer(entry.containerName, entry.containerType)
        ? l10n.addressBookCompanyAccountMaybe(name)
        : name;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final done = _done;
    final count = _selected.length;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const Center(child: CloseButton()),
        title: Text(l10n.contactsWriteAllToAddressBook),
      ),
      body: _existing.isEmpty && _new.isEmpty
          ? Center(child: Text(l10n.addressBookNothingMissing))
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(l10n.addressBookBulkExplanation),
                ),
                ..._section(l10n.addressBookSectionExisting, _existing),
                ..._section(l10n.addressBookSectionNew, _new),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          // Knopf und Fortschritt blenden über.
          child: MotionSwitcher(
            scale: 0.96,
            child: done != null
                ? LinearProgressIndicator(
                    key: const ValueKey('progress'),
                    value: count == 0 ? null : done / count,
                  )
                // Volle Breite wie ohne Überblenden.
                : SizedBox(
                    key: const ValueKey('button'),
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: count == 0 ? null : _run,
                      child: Text(l10n.addressBookTakeOver(count)),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
