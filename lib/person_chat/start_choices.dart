import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/network_reach.dart';
import 'package:matrix/matrix.dart';

/// Ein Kanal, über den sich mit einer Person ein neuer Chat anlegen lässt:
/// ein Netz mit [identifier] für `start-chat` der Bridge oder, bei [email],
/// eine Mail-Adresse aus dem Adressbuch.
typedef PersonStartChoice = ({
  ChatNetwork network,
  String identifier,
  String label,
  bool email,
});

/// Kanäle ohne Chat, in denen sich einer anlegen lässt: Steam-Freunde
/// (zusammengeführt), Nummern, die WhatsApp/Signal/Telegram bestätigt haben,
/// und Mail-Adressen ohne Mail-Chat.
List<PersonStartChoice> personStartChoices(ContactPerson person) => [
  for (final c in person.pending)
    if (!person.networks.contains(c.network))
      (
        network: c.network,
        identifier: c.userId.localpart!.replaceFirst('${c.network.name}_', ''),
        label: c.name,
        email: false,
      ),
  for (final network in NetworkReach.phoneNetworks)
    if (!person.networks.contains(network))
      for (final digits in NetworkReach.phoneDigits(
        person,
      ).where((d) => NetworkReach.reach(network, d) == true).take(1))
        (
          network: network,
          identifier: '+$digits',
          label: '+$digits',
          email: false,
        ),
  for (final address in person.emailsWithoutChat)
    (
      network: ChatNetwork.email,
      identifier: address,
      label: address,
      email: true,
    ),
];

/// Ob für [person] gerade noch eine Bridge nach einer Nummer gefragt wird.
bool personStartChoicesAsking(ContactPerson person) => [
  for (final network in NetworkReach.phoneNetworks)
    if (!person.networks.contains(network))
      for (final digits in NetworkReach.phoneDigits(person))
        NetworkReach.isAsking(network, digits),
].any((asking) => asking);
