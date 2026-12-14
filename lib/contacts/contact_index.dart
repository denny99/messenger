import 'dart:typed_data';

import 'package:fluffychat/networks/room_display_name.dart';
import 'package:matrix/matrix.dart';

import 'contact_book.dart';

/// Die Netze, aus denen Chats kommen. Die Bridges auf dem eigenen Server
/// legen für jede Person einen „Ghost“ an, dessen Matrix-ID mit dem Netz
/// beginnt (@whatsapp_…, @signal_…); alles andere ist ein normaler
/// Matrix-Nutzer.
enum ChatNetwork {
  whatsapp('WhatsApp', 'whatsapp'),
  signal('Signal', 'signal'),
  discord('Discord', 'discord'),
  googleChat('Google Chat', 'googlechat'),
  matrix('Matrix', null);

  final String label;
  final String? _logo;

  const ChatNetwork(this.label, this._logo);

  /// Logo unter assets/networks/, für Matrix keins.
  String? get logoAsset => _logo == null ? null : 'assets/networks/$_logo.png';

  static ChatNetwork ofUserId(String userId) {
    for (final network in values) {
      final logo = network._logo;
      if (logo != null && userId.startsWith('@${logo}_')) return network;
    }
    return matrix;
  }
}

final _whatsappPhone = RegExp(r'^@whatsapp_(\d+):');
final _phoneInText = RegExp(r'\+?\d[\d \-/().]{5,}\d');
final _networkSuffix = RegExp(
  r'\s*\((WA|WhatsApp|Signal|Discord|Google Chat)\)$',
  caseSensitive: false,
);

/// Macht aus einer Nummer, wie sie im Adressbuch steht, nur noch Ziffern mit
/// Ländervorwahl („0157 123“ → „49157123“, „0043 …“ → „43…“), damit sie sich
/// mit den Nummern aus den Ghost-IDs vergleichen lässt. Null bei allem, was
/// zu kurz für eine Telefonnummer ist.
String? normalizePhone(String number) {
  var n = number.replaceAll('(0)', '').replaceAll(RegExp(r'[\s\-()/.]'), '');
  if (n.startsWith('00')) {
    n = '+${n.substring(2)}';
  } else if (n.startsWith('0')) {
    n = '+49${n.substring(1)}';
  }
  final digits = n.replaceAll(RegExp(r'\D'), '');
  return digits.length < 6 ? null : digits;
}

/// Der Name ohne den Zusatz, den die Bridges anhängen („Anna (WA)“ → „Anna“).
String stripNetworkSuffix(String name) =>
    name.replaceFirst(_networkSuffix, '').trim();

/// Schlüssel für den Namensvergleich: ohne Netz-Zusatz, klein, Leerzeichen
/// zusammengezogen.
String _nameKey(String name) =>
    stripNetworkSuffix(name).toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Sortierschlüssel, der Umlaute wie im Telefonbuch einordnet.
String _sortKey(String name) => name
    .toLowerCase()
    .replaceAll('ä', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ß', 'ss');

/// Das Gegenüber eines Einzelchats, ohne Bridge-Bot. Bridges markieren ihre
/// Einzelchats nicht immer als m.direct, daher zählt auch ein Raum mit genau
/// einem anderen Mitglied (plus Bot).
String? directChatPartner(Room room) {
  if (room.isSpace) return null;
  final me = room.client.userID;
  final direct = room.directChatMatrixID;
  if (direct != null && direct != me && !isBridgeBot(direct)) return direct;
  var members = room.summary.mHeroes ?? const <String>[];
  if (members.isEmpty) {
    members = room
        .getParticipants(const [Membership.join])
        .map((u) => u.id)
        .toList();
  }
  final others = members
      .where((id) => id.isNotEmpty && id != me && !isBridgeBot(id))
      .toList();
  if (others.length != 1) return null;
  final bots = members.where(isBridgeBot).length;
  final joined = room.summary.mJoinedMemberCount ?? 0;
  if (joined - bots > 2) return null;
  return others.single;
}

/// Die Telefonnummer (nur Ziffern, mit Ländervorwahl) des Gegenübers, soweit
/// die Bridge sie verrät: WhatsApp in der Ghost-ID, Signal im Raumthema
/// (Bridge-Option number_in_topic).
String? chatPhoneDigits(Room room, String userId) {
  final whatsapp = _whatsappPhone.firstMatch(userId);
  if (whatsapp != null) return whatsapp.group(1);
  if (ChatNetwork.ofUserId(userId) == ChatNetwork.signal) {
    final match = _phoneInText.firstMatch(room.topic);
    if (match != null) return normalizePhone(match.group(0)!);
  }
  return null;
}

/// Die Nummer für den Anruf-Knopf im Chat, null wenn keine bekannt ist.
String? directChatPhoneDigits(Room room) {
  final partner = directChatPartner(room);
  return partner == null ? null : chatPhoneDigits(room, partner);
}

/// Ein Einzelchat mit einer Person in einem Netz.
class ContactChat {
  final ChatNetwork network;
  final Room room;
  final String userId;
  final String name;
  final Uri? avatarUrl;
  final String? phoneDigits;

  const ContactChat({
    required this.network,
    required this.room,
    required this.userId,
    required this.name,
    this.avatarUrl,
    this.phoneDigits,
  });

  static ContactChat? fromRoom(Room room) {
    final partner = directChatPartner(room);
    if (partner == null) return null;
    final user = room.getState(EventTypes.RoomMember, partner)?.asUser(room);
    final name = stripNetworkSuffix(
      user?.displayName ?? room.getDisplayNameWithoutBots(),
    );
    return ContactChat(
      network: ChatNetwork.ofUserId(partner),
      room: room,
      userId: partner,
      name: name.isEmpty ? partner : name,
      avatarUrl: user?.avatarUrl ?? room.avatar,
      phoneDigits: chatPhoneDigits(room, partner),
    );
  }
}

/// Eine Person: ein Eintrag aus dem Adressbuch mit den Chats, die zu ihr
/// passen, oder ein Chat-Gegenüber ohne Adressbuch-Eintrag (Discord- und
/// Google-Chat-Freunde haben meist keinen).
class ContactPerson {
  final String name;
  final ContactBookEntry? entry;
  final List<ContactPhone> phones;
  final List<ContactChat> chats = [];
  final String sortKey;

  ContactPerson._(this.name, this.entry, this.phones)
    : sortKey = _sortKey(name);

  factory ContactPerson.fromEntry(ContactBookEntry entry) {
    final name = entry.displayName.trim().isNotEmpty
        ? entry.displayName.trim()
        : entry.phones.isNotEmpty
        ? entry.phones.first.value
        : entry.emails.isNotEmpty
        ? entry.emails.first
        : 'Ohne Namen';
    return ContactPerson._(name, entry, List.of(entry.phones));
  }

  factory ContactPerson.fromChat(ContactChat chat) =>
      ContactPerson._(chat.name, null, []);

  Uint8List? get thumbnail => entry?.thumbnail;

  /// Das Profilbild aus einem der Chats, wenn das Adressbuch keins hat.
  Uri? get avatarUrl => chats
      .map((c) => c.avatarUrl)
      .firstWhere((u) => u != null, orElse: () => null);

  /// Die Netze in fester Reihenfolge, jedes nur einmal.
  List<ChatNetwork> get networks => ChatNetwork.values
      .where((n) => chats.any((c) => c.network == n))
      .toList();

  void _addChat(ContactChat chat) {
    if (chats.any((c) => c.room.id == chat.room.id)) return;
    chats.add(chat);
    chats.sort((a, b) => a.network.index.compareTo(b.network.index));
    final digits = chat.phoneDigits;
    if (digits != null &&
        !phones.any((p) => normalizePhone(p.value) == digits)) {
      phones.add(ContactPhone(label: chat.network.label, value: '+$digits'));
    }
  }

  bool matches(String query) {
    if (query.isEmpty) return true;
    if (sortKey.contains(_sortKey(query))) return true;
    final digits = query.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 3) {
      return phones.any(
        (p) => p.value.replaceAll(RegExp(r'\D'), '').contains(digits),
      );
    }
    return false;
  }
}

/// Führt Adressbuch und Einzelchats aus allen Netzen zu einer Liste von
/// Personen zusammen: erst über die Telefonnummer, dann über den Namen ohne
/// Netz-Zusatz. Was zu keinem Eintrag passt, wird eine eigene Person.
List<ContactPerson> buildContactIndex(
  Client client,
  List<ContactBookEntry> book,
) {
  final people = <ContactPerson>[];
  final byPhone = <String, ContactPerson>{};
  final byName = <String, ContactPerson>{};

  for (final entry in book) {
    final person = ContactPerson.fromEntry(entry);
    people.add(person);
    for (final phone in entry.phones) {
      final digits = normalizePhone(phone.value);
      if (digits != null) byPhone.putIfAbsent(digits, () => person);
    }
    final key = _nameKey(entry.displayName);
    if (key.isNotEmpty) byName.putIfAbsent(key, () => person);
  }

  final chats = client.rooms
      .where((room) => room.membership == Membership.join)
      .map(ContactChat.fromRoom)
      .whereType<ContactChat>();
  for (final chat in chats) {
    final digits = chat.phoneDigits;
    final key = _nameKey(chat.name);
    var person = digits == null ? null : byPhone[digits];
    person ??= byName[key];
    if (person == null) {
      person = ContactPerson.fromChat(chat);
      people.add(person);
      byName[key] = person;
    }
    if (digits != null) byPhone.putIfAbsent(digits, () => person!);
    person._addChat(chat);
  }

  people.sort((a, b) => a.sortKey.compareTo(b.sortKey));
  return people;
}
