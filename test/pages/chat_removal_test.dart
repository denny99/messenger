import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/pages/chat_list/chat_removal.dart';
import 'package:fluffychat/pages/chat_list/chat_swipe_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  final l10n = L10nDe();

  setUpAll(() async {
    client = Client(
      'chat_removal',
      database: await MatrixSdkDatabase.init(
        'chat_removal',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(
    String id, {
    Membership membership = Membership.join,
    bool archived = false,
  }) {
    final r = Room(id: RoomId(id), client: client, membership: membership);
    if (archived) {
      r.roomAccountData['m.tag'] = BasicEvent(
        type: 'm.tag',
        content: {
          'tags': {kArchiveTag: <String, Object?>{}},
        },
      );
    }
    return r;
  }

  test('Archiviert gilt ein Eintrag nur, wenn alle beigetretenen Räume es '
      'sind', () {
    expect(allArchived([room('!a:x', archived: true)]), isTrue);
    expect(allArchived([room('!a:x', archived: true), room('!b:x')]), isFalse);
    // Verlassene Räume zählen nicht mit.
    expect(
      allArchived([
        room('!a:x', archived: true),
        room('!b:x', membership: Membership.leave),
      ]),
      isTrue,
    );
    expect(allArchived([]), isFalse);
  });

  test('Archivieren ändert nur die Räume, die noch nicht so sind', () {
    final a = room('!a:x', archived: true);
    final b = room('!b:x');
    final left = room('!c:x', membership: Membership.leave);
    expect(roomsToToggleArchive([a, b, left], archive: true), [b]);
    expect(roomsToToggleArchive([a, b, left], archive: false), [a]);
  });

  test('Löschen trifft beigetretene Räume und Einladungen der Person', () {
    final joined = room('!a:x');
    final invite = room('!b:x', membership: Membership.invite);
    final left = room('!c:x', membership: Membership.leave);
    expect(roomsToDelete([joined, invite, left]), [joined, invite]);
  });

  test('Dialogtext nennt die Netze, in denen der Chat bleibt', () {
    expect(
      deleteChatTitle(l10n, 'Marvin', group: false),
      'Den Chat mit Marvin löschen?',
    );
    expect(
      deleteChatMessage(
        l10n: l10n,
        networks: [ChatNetwork.signal, ChatNetwork.whatsapp],
        mail: false,
      ),
      'Die Nachrichten verschwinden aus dem Messenger. '
      'In WhatsApp und Signal bleibt der Chat bestehen.',
    );
    expect(
      deleteChatMessage(
        l10n: l10n,
        networks: [
          ChatNetwork.discord,
          ChatNetwork.whatsapp,
          ChatNetwork.signal,
        ],
        mail: false,
      ),
      contains('In WhatsApp, Signal und Discord bleibt'),
    );
    final mail = deleteChatMessage(
      l10n: l10n,
      networks: [ChatNetwork.email],
      mail: true,
    );
    expect(mail, isNot(contains('bleibt der Chat')));
    expect(mail, contains('Papierkorb'));
    expect(
      deleteChatMessage(l10n: l10n, networks: [], mail: false),
      'Die Nachrichten verschwinden aus dem Messenger.',
    );
  });
}
