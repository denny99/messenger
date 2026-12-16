import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/contacts/network_reach.dart';
import 'package:fluffychat/contacts/steam_friends.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat_list/search_title.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Kontakte aus dem Adressbuch ohne Chat, die zur Suche passen. Personen mit
/// Chat stehen schon als Chats in der Liste. Ein Tipp öffnet die
/// Kontaktkarte, dort lässt sich ein WhatsApp- oder Signal-Chat beginnen.
class ContactSearchResults extends StatelessWidget {
  final Client client;
  final String query;

  const ContactSearchResults({
    super.key,
    required this.client,
    required this.query,
  });

  static const _max = 8;

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    final book = ContactBook.cached?.entries;
    if (q.isEmpty || book == null || book.isEmpty) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int>(
      valueListenable: NetworkReach.changed,
      builder: (context, _, _) {
        final people =
            buildContactIndex(
                  client,
                  book,
                  ContactMerges.of(client),
                  SteamFriends.pendingContacts(client),
                ).people
                .where(
                  (p) =>
                      (p.entry != null || p.pending.isNotEmpty) &&
                      p.chats.isEmpty &&
                      p.matches(q),
                )
                .take(_max)
                .toList();
        if (people.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchTitle(
              title: L10n.of(context).chatListContactsWithoutChat,
              icon: const Icon(Icons.contacts_outlined),
            ),
            for (final person in people)
              ListTile(
                leading: PersonAvatar(person),
                title: Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Row(
                  children: [
                    for (final network in {
                      if (NetworkReach.whatsAppWithoutChat(person) != null)
                        ChatNetwork.whatsapp,
                      for (final c in person.pending) c.network,
                    })
                      Padding(
                        padding: const EdgeInsets.only(right: 4, top: 2),
                        child: Opacity(
                          opacity: 0.45,
                          child: NetworkLogo(network, size: 18),
                        ),
                      ),
                    if (person.phones.isNotEmpty)
                      Flexible(
                        child: Text(
                          person.phones.first.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
                onTap: () => context.push(
                  Uri(
                    path: '/rooms/contacts',
                    queryParameters: person.entry != null
                        ? {'entry': person.entry!.id}
                        : {'user': person.pending.first.userId},
                  ).toString(),
                ),
              ),
          ],
        );
      },
    );
  }
}
