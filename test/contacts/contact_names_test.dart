// ignore_for_file: invalid_use_of_internal_member

import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:fluffychat/contacts/contact_names.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const wa = '@whatsapp_4915111111111:x';
  const discord = '@discord_42:x';
  const anna = ContactBookEntry(
    id: '1',
    displayName: 'Anna Adler',
    phones: [ContactPhone(label: 'mobil', value: '0151 11111111')],
    emails: [],
  );

  late Client client;
  setUpAll(() async {
    client = Client(
      'contact_names_test',
      database: await MatrixSdkDatabase.init(
        'contact_names_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room dm(String id, String partner, String name) =>
      Room(
        id: RoomId(id),
        client: client,
        membership: Membership.join,
        summary: RoomSummary.fromJson({
          'm.heroes': [partner],
          'm.joined_member_count': 2,
        }),
      )..setState(
        StrippedStateEvent(
          type: EventTypes.RoomMember,
          content: {'membership': 'join', 'displayname': name},
          senderId: UserId(partner),
          stateKey: partner,
        ),
      );

  void setNames(ContactNames names) =>
      client.accountData[contactNamesAccountDataType] = BasicEvent(
        type: contactNamesAccountDataType,
        content: names.toJson(),
      );

  late Room waRoom;
  setUp(() {
    waRoom = dm('!wa:x', wa, 'Anna (WA)');
    final rooms = [waRoom, dm('!dc:x', discord, 'xX_paul_Xx')];
    client.rooms.addAll(rooms);
    addTearDown(() {
      rooms.forEach(client.rooms.remove);
      client.accountData.remove(contactNamesAccountDataType);
    });
  });

  ContactPerson personOf(
    String userId, {
    List<ContactBookEntry> book = const [],
  }) => buildContactIndex(
    client,
    book,
  ).people.firstWhere((p) => p.keys.contains(userId));

  test('eigener Name gilt in Index, Raum und Absender', () {
    setNames(ContactNames.empty.withName([discord], ' Paul '));
    final paul = personOf(discord);
    expect(paul.name, 'Paul');
    expect(paul.originalName, 'xX_paul_Xx');
    expect(paul.sortKey, contactSortKey('Paul'));
    expect(paul.matches('paul_x'), isTrue, reason: 'alter Name findbar');
    final room = client.rooms.last;
    expect(room.getDisplayNameWithoutBots(), 'Paul');
    // Ohne m.direct setzt das SDK „Group with“ davor.
    expect(room.getNetworkDisplayName(), endsWith('xX_paul_Xx'));
    expect(
      room
          .unsafeGetUserFromMemoryOrFallback(UserId(discord))
          .calcCleanDisplayname(),
      'Paul',
    );
    expect(waRoom.getDisplayNameWithoutBots(), endsWith('Anna'));
  });

  test('schlägt das Adressbuch und lässt es in Ruhe', () {
    final before = personOf(wa, book: [anna]);
    setNames(ContactNames.empty.withName(before.keys, 'Schwesterherz'));
    final person = personOf(wa, book: [anna]);
    expect(person.name, 'Schwesterherz');
    expect(person.entry!.displayName, 'Anna Adler');
    expect(person.keys, before.keys);
    expect(person.chats.single.name, 'Anna');
  });

  test('eine Gruppe heißt nach ihrer Raum-ID', () {
    setNames(ContactNames.empty.withName([waRoom.id], 'Web Dev'));
    expect(waRoom.getDisplayNameWithoutBots(), 'Web Dev');
    expect(waRoom.getNetworkDisplayName(), endsWith('Anna'));
    expect(personOf(wa).name, 'Anna', reason: 'die Person bleibt');
  });

  test('leerer Name nimmt den eigenen zurück', () {
    final names = ContactNames.empty.withName([wa, discord], 'A');
    expect(names.withName([wa, discord], '  ').names, isEmpty);
    expect(names.withName([wa], null).names, {discord: 'A'});
  });

  test('Adressbuch-Schlüssel nur ohne Chat', () {
    expect(ContactNames.empty.withName(['ab:anna', wa], 'A').names, {wa: 'A'});
    expect(ContactNames.empty.withName(['ab:anna'], 'A').names, {
      'ab:anna': 'A',
    });
    expect(ContactNames.empty.withName(['ab:'], 'A').names, isEmpty);
  });

  test('Zusammenführen gibt den Namen weiter', () {
    final merges = ContactMerges.empty.withGroup([wa, discord]);
    final names = ContactNames.empty
        .withName([discord], 'Paul')
        .spreadOver(merges.groups);
    expect(names.names, {wa: 'Paul', discord: 'Paul'});
  });

  test('kaputte Account-Daten stören nicht', () {
    expect(ContactNames.fromJson({'names': 'x'}).names, isEmpty);
    expect(
      ContactNames.fromJson({
        'names': {'a': 1, 'b': '', 'c': 'C'},
      }).names,
      {'c': 'C'},
    );
  });
}
