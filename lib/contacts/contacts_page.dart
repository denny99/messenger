import 'dart:async';

import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

import 'contact_book.dart';
import 'contact_index.dart';

/// Kontakte: Adressbuch und Chat-Partner aus allen Netzen in einer Liste, mit
/// Knöpfen zum Anrufen, für SMS und zum Öffnen des Chats. Damit ersetzt die
/// App das Telefonbuch und die einzelnen Messenger.
///
/// Nach dem Zugriff aufs Adressbuch fragt erst diese Seite, nie der App-Start.
/// Ohne Adressbuch (verweigert, andere Plattform) zeigt sie nur die Chats.
class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  List<ContactBookEntry> _book = const [];
  List<ContactPerson> _people = const [];
  bool _loadingBook = true;
  String? _bookHint;
  String _query = '';
  late final Client _client;
  StreamSubscription? _syncSub;

  @override
  void initState() {
    super.initState();
    _client = Matrix.of(context).client;
    _people = buildContactIndex(_client, _book);
    _syncSub = _client.onSync.stream
        .where((s) => s.hasRoomUpdate)
        .rateLimit(const Duration(seconds: 2))
        .listen((_) => setState(_rebuild));
    _loadBook();
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  void _rebuild() => _people = buildContactIndex(_client, _book);

  Future<void> _loadBook() async {
    try {
      var status = await ContactBook.status();
      if (status == ContactBookStatus.notDetermined) {
        status = await ContactBook.requestAccess()
            ? ContactBookStatus.authorized
            : ContactBookStatus.denied;
      }
      if (status == ContactBookStatus.denied) {
        _bookHint =
            'Kein Zugriff auf das Adressbuch. In den Systemeinstellungen unter '
            'Datenschutz › Kontakte erlauben, dann stehen hier alle Kontakte.';
      } else {
        _book = await ContactBook.getAll();
      }
    } on MissingPluginException {
      _bookHint =
          'Das Adressbuch gibt es auf diesem Gerät nicht, hier stehen nur die '
          'Chats.';
    } catch (e, s) {
      Logs().w('Adressbuch nicht lesbar', e, s);
      _bookHint = 'Das Adressbuch ließ sich nicht lesen.';
    }
    if (!mounted) return;
    setState(() {
      _loadingBook = false;
      _rebuild();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final people = _people.where((p) => p.matches(_query.trim())).toList();
    final hint = _bookHint;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: FluffyThemes.isColumnMode(context)
            ? null
            : Center(child: BackButton(onPressed: () => context.go('/rooms'))),
        title: const Text('Kontakte'),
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
                    itemBuilder: (context, i) => _PersonTile(people[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  final ContactPerson person;

  const _PersonTile(this.person);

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
      onTap: () => showAdaptiveBottomSheet(
        context: context,
        builder: (context) => _PersonSheet(person),
      ),
    );
  }
}

/// Bild aus dem Adressbuch, sonst das Profilbild aus einem Chat, sonst
/// Initialen.
class PersonAvatar extends StatelessWidget {
  final ContactPerson person;
  final double size;

  const PersonAvatar(this.person, {this.size = Avatar.defaultSize, super.key});

  @override
  Widget build(BuildContext context) {
    final thumbnail = person.thumbnail;
    if (thumbnail != null) {
      return ClipOval(
        child: Image.memory(
          thumbnail,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    return Avatar(mxContent: person.avatarUrl, name: person.name, size: size);
  }
}

/// Rundes Logo eines Netzes, für Matrix ein Symbol.
class NetworkLogo extends StatelessWidget {
  final ChatNetwork network;
  final double size;

  const NetworkLogo(this.network, {this.size = 18, super.key});

  @override
  Widget build(BuildContext context) {
    final asset = network.logoAsset;
    if (asset != null) {
      return ClipOval(
        child: Image.asset(asset, width: size, height: size),
      );
    }
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.forum_outlined,
        size: size * 0.6,
        color: theme.colorScheme.onPrimaryContainer,
      ),
    );
  }
}

class _PersonSheet extends StatelessWidget {
  final ContactPerson person;

  const _PersonSheet(this.person);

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
        ],
      ),
    );
  }
}
