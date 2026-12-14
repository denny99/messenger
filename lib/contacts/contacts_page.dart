import 'dart:async';

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import 'address_book_writeback.dart';
import 'contact_book.dart';
import 'contact_index.dart';
import 'contact_merges.dart';
import 'contact_widgets.dart';

/// Kontakte: Adressbuch und Chat-Partner aus allen Netzen in einer Liste, mit
/// Knöpfen zum Anrufen, für SMS und zum Öffnen des Chats. Damit ersetzt die
/// App das Telefonbuch und die einzelnen Messenger.
///
/// Nach dem Zugriff aufs Adressbuch fragt erst diese Seite, nie der App-Start.
/// Ohne Adressbuch (verweigert, andere Plattform) zeigt sie nur die Chats.
/// Das Menü oben führt zu den Vorschlägen (gleiche Namen) und schreibt die
/// Chats ins Adressbuch zurück, damit Zuordnungen auf allen Geräten halten.
class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

enum _MenuAction { suggestions, writeAll, reload }

class _ContactsPageState extends State<ContactsPage> {
  List<ContactBookEntry> _book = const [];
  ContactIndex _index = const ContactIndex([], []);
  bool _loadingBook = true;
  String? _bookHint;
  String _query = '';
  late final Client _client;
  StreamSubscription? _syncSub;

  @override
  void initState() {
    super.initState();
    _client = Matrix.of(context).client;
    // Erst das zuletzt gelesene Adressbuch zeigen, dann frisch lesen: es kann
    // sich in der Kontakte-App geändert haben.
    final cached = ContactBook.cached;
    if (cached != null) {
      _book = cached.entries;
      _bookHint = cached.hint;
    }
    _rebuild();
    _syncSub = _client.onSync.stream
        .where(
          (s) =>
              s.hasRoomUpdate ||
              (s.accountData?.any((e) => e.type == contactsAccountDataType) ??
                  false),
        )
        .rateLimit(const Duration(seconds: 2))
        .listen((_) => setState(_rebuild));
    _loadBook(force: true);
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  void _rebuild() =>
      _index = buildContactIndex(_client, _book, ContactMerges.of(_client));

  Future<void> _loadBook({bool force = false}) async {
    if (force && !_loadingBook) setState(() => _loadingBook = true);
    final load = await ContactBook.load(force: force);
    if (!mounted) return;
    setState(() {
      _book = load.entries;
      _bookHint = load.hint;
      _loadingBook = false;
      _rebuild();
    });
  }

  /// Ob das Adressbuch beschreibbar ist (Zugriff da, Apple-Gerät).
  bool get _canWrite => _bookHint == null && !_loadingBook;

  Future<void> _openSuggestions() async {
    await context.push('/rooms/contacts/suggestions');
    if (mounted) setState(_rebuild);
  }

  Future<void> _writeAll() async {
    final written = await showAdaptiveBottomSheet<bool>(
      context: context,
      builder: (context) => AddressBookBulkSheet(_index.people),
    );
    if (written == true) await _loadBook(force: true);
  }

  void _onMenu(_MenuAction action) {
    switch (action) {
      case _MenuAction.suggestions:
        _openSuggestions();
      case _MenuAction.writeAll:
        _writeAll();
      case _MenuAction.reload:
        _loadBook(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final people = _index.people
        .where((p) => p.matches(_query.trim()))
        .toList();
    final hint = _bookHint;
    final suggestions = _index.suggestions.length;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: FluffyThemes.isColumnMode(context)
            ? null
            : Center(child: BackButton(onPressed: () => context.go('/rooms'))),
        title: const Text('Kontakte'),
        actions: [
          PopupMenuButton<_MenuAction>(
            icon: Badge(
              isLabelVisible: suggestions > 0,
              label: Text('$suggestions'),
              child: const Icon(Icons.more_vert),
            ),
            onSelected: _onMenu,
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _MenuAction.suggestions,
                child: ListTile(
                  leading: const Icon(Icons.call_merge_outlined),
                  title: Text('Vorschläge zusammenführen ($suggestions)'),
                ),
              ),
              PopupMenuItem(
                value: _MenuAction.writeAll,
                enabled: _canWrite,
                child: const ListTile(
                  leading: Icon(Icons.contact_page_outlined),
                  title: Text('Alle ins Adressbuch übernehmen'),
                ),
              ),
              const PopupMenuItem(
                value: _MenuAction.reload,
                child: ListTile(
                  leading: Icon(Icons.refresh_outlined),
                  title: Text('Adressbuch neu laden'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              textInputAction: TextInputAction.search,
              onChanged: (text) => setState(() => _query = text),
              decoration: InputDecoration(
                filled: true,
                fillColor: theme.colorScheme.secondaryContainer,
                border: OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.circular(99),
                ),
                hintText: 'Name oder Nummer suchen',
                hintStyle: TextStyle(
                  color: theme.colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.normal,
                ),
                prefixIcon: Icon(
                  Icons.search_outlined,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          if (hint != null)
            ListTile(
              leading: const Icon(Icons.info_outlined),
              title: Text(hint, style: theme.textTheme.bodySmall),
            ),
          if (suggestions > 0 && _query.isEmpty)
            ListTile(
              leading: const Icon(Icons.call_merge_outlined),
              title: Text(
                suggestions == 1
                    ? '1 Vorschlag zum Zusammenführen'
                    : '$suggestions Vorschläge zum Zusammenführen',
              ),
              trailing: const Icon(Icons.chevron_right_outlined),
              tileColor: theme.colorScheme.tertiaryContainer,
              textColor: theme.colorScheme.onTertiaryContainer,
              iconColor: theme.colorScheme.onTertiaryContainer,
              onTap: _openSuggestions,
            ),
          if (_loadingBook) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: people.isEmpty && !_loadingBook
                ? Center(
                    child: Text(
                      _query.isEmpty
                          ? 'Noch keine Kontakte'
                          : 'Keine Kontakte gefunden',
                    ),
                  )
                : ListView.builder(
                    itemCount: people.length,
                    itemBuilder: (context, i) => _PersonTile(
                      people[i],
                      onTap: () => _openPerson(people[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPerson(ContactPerson person) async {
    final changed = await showAdaptiveBottomSheet<_SheetResult>(
      context: context,
      builder: (context) =>
          _PersonSheet(person, people: _index.people, canWrite: _canWrite),
    );
    switch (changed) {
      case _SheetResult.book:
        await _loadBook(force: true);
      case _SheetResult.merged:
        if (mounted) setState(_rebuild);
      case null:
    }
  }
}

/// Was im Blatt einer Person geändert wurde, damit die Liste neu baut.
enum _SheetResult { book, merged }

class _PersonTile extends StatelessWidget {
  final ContactPerson person;
  final VoidCallback onTap;

  const _PersonTile(this.person, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final networks = person.networks;
    return ListTile(
      leading: PersonAvatar(person),
      title: Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: networks.isNotEmpty
          ? Row(
              children: [
                for (final network in networks)
                  Padding(
                    padding: const EdgeInsets.only(right: 4, top: 2),
                    child: NetworkLogo(network, size: 18),
                  ),
              ],
            )
          : person.phones.isNotEmpty
          ? Text(
              person.phones.first.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : null,
      onTap: onTap,
    );
  }
}

class _PersonSheet extends StatelessWidget {
  final ContactPerson person;
  final List<ContactPerson> people;
  final bool canWrite;

  const _PersonSheet(
    this.person, {
    required this.people,
    required this.canWrite,
  });

  Future<void> _writeBack(BuildContext context) async {
    final navigator = Navigator.of(context);
    if (await writePersonToAddressBook(context, person)) {
      navigator.pop(_SheetResult.book);
    }
  }

  /// Mit einer anderen Person zusammenführen: als Gruppe in den
  /// Account-Daten, gilt also auf allen Geräten. Zwei Adressbuch-Einträge
  /// stehen nicht zur Wahl, die legt man in der Kontakte-App zusammen.
  Future<void> _merge(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final client = Matrix.of(context).client;
    final other = await showAdaptiveBottomSheet<ContactPerson>(
      context: context,
      builder: (context) => _MergePicker(person, [
        for (final p in people)
          if (p != person && (person.entry == null || p.entry == null)) p,
      ]),
    );
    if (other == null) return;
    try {
      await ContactMerges.of(
        client,
      ).withGroup({...person.keys, ...other.keys}).save(client);
    } catch (e, s) {
      Logs().w('Zusammenführung nicht gespeichert', e, s);
      messenger.showSnackBar(
        const SnackBar(content: Text('Ließ sich nicht speichern.')),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text('${person.name} und ${other.name} zusammengeführt'),
      ),
    );
    navigator.pop(_SheetResult.merged);
  }

  Future<void> _launch(
    BuildContext context,
    String scheme,
    String number,
  ) async {
    final uri = Uri(
      scheme: scheme,
      path: number.replaceAll(RegExp(r'[^\d+*#]'), ''),
    );
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } catch (e, s) {
      Logs().w('Konnte $uri nicht öffnen', e, s);
    }
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text('$number ließ sich nicht öffnen')),
      );
    }
  }

  void _openChat(BuildContext context, ContactChat chat) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.go('/rooms/${chat.room.id}');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const Center(child: CloseButton()),
        title: Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          const SizedBox(height: 8),
          Center(child: PersonAvatar(person, size: 88)),
          const SizedBox(height: 16),
          for (final phone in person.phones) ...[
            ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: Text(phone.value),
              subtitle: phone.label.isEmpty ? null : Text(phone.label),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.call_outlined),
                    label: const Text('Anrufen'),
                    onPressed: () => _launch(context, 'tel', phone.value),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.sms_outlined),
                    label: const Text('SMS'),
                    onPressed: () => _launch(context, 'sms', phone.value),
                  ),
                ],
              ),
            ),
          ],
          if (person.chats.isNotEmpty) ...[
            if (person.phones.isNotEmpty) const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Chats',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            for (final chat in person.chats)
              ListTile(
                leading: NetworkLogo(chat.network, size: 32),
                title: Text(chat.network.label),
                subtitle: Text(
                  chat.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_outlined),
                onTap: () => _openChat(context, chat),
              ),
          ],
          if (person.phones.isEmpty && person.chats.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Keine Telefonnummer und kein Chat',
                textAlign: TextAlign.center,
              ),
            ),
          const Divider(),
          if (person.entry case final entry?)
            ListTile(
              leading: const Icon(Icons.contact_page_outlined),
              title: const Text('Im Adressbuch'),
              subtitle: entry.containerName.isEmpty
                  ? null
                  : Text('Konto: ${entry.containerName}'),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (canWrite && person.chats.isNotEmpty)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.person_add_alt_outlined),
                    label: Text(
                      person.entry == null
                          ? 'Im Adressbuch anlegen'
                          : 'Im Adressbuch ergänzen',
                    ),
                    onPressed: () => _writeBack(context),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.call_merge_outlined),
                  label: const Text('Mit … zusammenführen'),
                  onPressed: () => _merge(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Durchsuchbare Liste, um die Person zu wählen, mit der zusammengeführt
/// wird.
class _MergePicker extends StatefulWidget {
  final ContactPerson person;
  final List<ContactPerson> candidates;

  const _MergePicker(this.person, this.candidates);

  @override
  State<_MergePicker> createState() => _MergePickerState();
}

class _MergePickerState extends State<_MergePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.candidates
        .where((p) => p.matches(_query.trim()))
        .toList();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: const Center(child: CloseButton()),
        title: Text(
          'Mit ${widget.person.name} zusammenführen',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextField(
              autofocus: true,
              onChanged: (text) => setState(() => _query = text),
              decoration: const InputDecoration(
                hintText: 'Name oder Nummer suchen',
                prefixIcon: Icon(Icons.search_outlined),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) => InkWell(
                onTap: () => Navigator.of(context).pop(list[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: PersonSummary(list[i]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
