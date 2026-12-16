// ignore_for_file: invalid_use_of_internal_member


import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const annaWa = '@whatsapp_4915111111111:x';
  const annaSignal = '@signal_0a0b0c0d-1111-4222-8333-444455556666:x';
  const anna = ContactBookEntry(
    id: '1',
    displayName: 'Anna Adler',
    phones: [ContactPhone(label: 'mobil', value: '0151 11111111')],
    emails: [],
  );

  late Client client;
  setUpAll(() async {
    client = Client(
      'split_person_test',
      database: await MatrixSdkDatabase.init(
        'split_person_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room dm(String id, String partner, String name, {String topic = ''}) {
    final r = Room(
      id: RoomId(id),
      client: client,
      membership: Membership.join,
      summary: RoomSummary.fromJson({
        'm.heroes': [partner],
        'm.joined_member_count': 2,
      }),
    );
    r.setState(
      StrippedStateEvent(
        type: EventTypes.RoomMember,
        content: {'membership': 'join', 'displayname': name},
        senderId: UserId(partner),
        stateKey: partner,
      ),
    );
    if (topic.isNotEmpty) {
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomTopic,
          content: {'topic': topic},
          senderId: UserId(partner),
          stateKey: '',
        ),
      );
    }
    return r;
  }

  setUp(() {
    final rooms = [
      dm('!wa:x', annaWa, 'Anna (WA)'),
      // Dieselbe Nummer bei Signal: automatisch dieselbe Person.
      dm('!sig:x', annaSignal, 'Anna S.', topic: 'Signal +49 151 11111111'),
    ];
    client.rooms.addAll(rooms);
    addTearDown(() => rooms.forEach(client.rooms.remove));
  });

  ContactPerson? personWith(List<ContactPerson> people, String userId) =>
      people.where((p) => p.keys.contains(userId)).firstOrNull;

  test('ohne Trennung: Adressbuch, WhatsApp und Signal sind eine Person', () {
    final people = buildContactIndex(client, const [anna]).people;
    expect(people, hasLength(1));
    expect(people.single.keys, {'ab:anna adler', annaWa, annaSignal});
  });

  test('getrennter Chat bleibt draußen, trotz gleicher Nummer', () {
    final before = buildContactIndex(client, const [anna]).people.single;
    final merges = ContactMerges.empty.withSplit(annaSignal, before.keys);
    final people = buildContactIndex(client, const [anna], merges).people;
    expect(people, hasLength(2));
    expect(personWith(people, annaWa)!.keys, {'ab:anna adler', annaWa});
    expect(personWith(people, annaSignal)!.keys, {annaSignal});
  });

  test('von Hand zusammenführen hebt die Trennung auf', () {
    final before = buildContactIndex(client, const [anna]).people.single;
    final split = ContactMerges.empty.withSplit(annaSignal, before.keys);
    final parts = buildContactIndex(client, const [anna], split).people;
    final a = personWith(parts, annaWa)!;
    final b = personWith(parts, annaSignal)!;
    final merged = split.withoutRejectedBetween(a.keys, b.keys).withGroup({
      ...a.keys,
      ...b.keys,
    });
    final people = buildContactIndex(client, const [anna], merged).people;
    expect(people, hasLength(1));
    expect(people.single.keys, {'ab:anna adler', annaWa, annaSignal});
  });

  test('Trennen löst den Schlüssel auch aus Gruppen von Hand', () {
    final merges = ContactMerges.empty
        .withGroup({annaWa, annaSignal, '@bert:x'})
        .withSplit('@bert:x', {annaWa, annaSignal, '@bert:x'});
    expect(merges.groups.single, {annaWa, annaSignal});
    expect(merges.rejected, [('@bert:x', annaWa), ('@bert:x', annaSignal)]);
  });
}
