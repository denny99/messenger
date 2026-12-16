// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/email_compose.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/person_chat/mailbox_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'mailbox_choice_test',
      database: await MatrixSdkDatabase.init(
        'mailbox_choice_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  const denny = 'denny.preis@family-price.de';
  const elena = 'elena.preis@family-price.de';
  const mailboxes = [denny, elena];

  /// Ein Mail-Raum wie von matrimail: Bridge-Info mit Portal und Konto.
  Room mailRoom(
    String id, {
    String? receiver,
    String? portal,
    String type = 'm.bridge',
  }) {
    final room = Room(id: RoomId(id), client: client);
    room.setState(
      StrippedStateEvent(
        type: type,
        stateKey: 'net.maunium.email://email/$id',
        senderId: UserId('@emailbot:family-price.de'),
        content: {
          'bridgebot': '@emailbot:family-price.de',
          'protocol': {'id': 'email', 'displayname': 'Email'},
          'channel': {'id': ?portal, 'fi.mau.receiver': ?receiver},
        },
      ),
    );
    return room;
  }

  Event replyIn(Room room) => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'Hallo'},
    eventId: EventId('\$mail'),
    senderId: UserId('@email_x:family-price.de'),
    originServerTs: DateTime.fromMillisecondsSinceEpoch(1),
    room: room,
  );

  group('Postfach aus der Bridge-Info', () {
    test('fi.mau.receiver ohne email:', () {
      final room = mailRoom(
        '!a:x',
        receiver: 'email:$denny',
        portal: 'contact:marvin@example.de',
      );
      expect(mailboxOfRoom(room), denny);
      expect(mailContactOfRoom(room), 'marvin@example.de');
    });

    test('auch aus uk.half-shot.bridge', () {
      final room = mailRoom(
        '!b:x',
        receiver: 'email:$elena',
        type: 'uk.half-shot.bridge',
      );
      expect(mailboxOfRoom(room), elena);
      expect(mailContactOfRoom(room), isNull);
    });

    test('ohne Bridge-Info, ohne Konto oder fremdes Netz: null', () {
      expect(mailboxOfRoom(Room(id: RoomId('!c:x'), client: client)), isNull);
      expect(mailboxOfRoom(mailRoom('!d:x', portal: 'contact:a@b.de')), isNull);
      expect(mailboxOfRoom(mailRoom('!e:x', receiver: '4917012345')), isNull);
      expect(
        mailContactOfRoom(mailRoom('!f:x', portal: 'group:abc123')),
        isNull,
      );
    });
  });

  test('Postfächer aus whoami', () {
    expect(
      mailboxesOfLogins([
        ProvisioningLogin(id: 'email:$denny', name: denny),
        ProvisioningLogin(id: 'login-2', name: 'Elena', email: elena),
        ProvisioningLogin(id: 'email:$denny', name: denny),
        ProvisioningLogin(id: 'login-3', name: 'ohne Adresse'),
      ]),
      [denny, elena],
    );
  });

  group('Mail-Chat beim anderen Postfach', () {
    late final atDenny = mailRoom(
      '!denny:x',
      receiver: 'email:$denny',
      portal: 'contact:marvin@example.de',
    );
    late final atElenaOther = mailRoom(
      '!elena-alt:x',
      receiver: 'email:$elena',
      portal: 'contact:marvin@arbeit.de',
    );
    late final atElena = mailRoom(
      '!elena:x',
      receiver: 'email:Elena.Preis@family-price.de',
      portal: 'contact:Marvin@example.de',
    );

    test('nimmt den Raum mit demselben Kontakt', () {
      expect(
        mailRoomForMailbox(
          [atDenny, atElenaOther, atElena],
          elena,
          contact: 'marvin@example.de',
        ),
        atElena,
      );
    });

    test('sonst einen anderen Kontakt-Raum beim Postfach', () {
      expect(
        mailRoomForMailbox(
          [atDenny, atElenaOther],
          elena,
          contact: 'marvin@example.de',
        ),
        atElenaOther,
      );
    });

    test('kein Raum beim Postfach: null (dann anlegen)', () {
      expect(
        mailRoomForMailbox([atDenny], elena, contact: 'marvin@example.de'),
        isNull,
      );
    });
  });

  group('Postfach-Knopf', () {
    late final room = mailRoom(
      '!k:x',
      receiver: 'email:$denny',
      portal: 'contact:marvin@example.de',
    );

    test('nur im Mail-Kanal mit mehreren geladenen Postfächern', () {
      expect(
        mailboxChoiceFor(room: room, mail: false, mailboxes: mailboxes),
        isNull,
      );
      expect(mailboxChoiceFor(room: room, mail: true), isNull);
      expect(
        mailboxChoiceFor(room: room, mail: true, mailboxes: const [denny]),
        isNull,
      );
      final choice = mailboxChoiceFor(
        room: room,
        mail: true,
        mailboxes: mailboxes,
      )!;
      expect(choice.current, denny);
      expect(choice.locked, isFalse);
      expect(choice.isCurrent('Denny.Preis@family-price.de'), isTrue);
      expect(choice.label(L10nDe()), 'denny.preis');
      expect(choice.tooltip(L10nDe()), 'Senden von $denny');
    });

    test('bei einer Antwort gesperrt, mit dem Postfach der Ursprungs-Mail', () {
      final origin = mailRoom('!o:x', receiver: 'email:$elena');
      final choice = mailboxChoiceFor(
        room: room,
        mail: true,
        replyTo: replyIn(origin),
        mailboxes: mailboxes,
      )!;
      expect(choice.locked, isTrue);
      expect(choice.current, elena);
      expect(
        choice.tooltip(L10nDe()),
        'Die Antwort geht von $elena, dort kam die Mail an',
      );
    });

    test('Antwort ohne bekanntes Postfach: kein Knopf', () {
      final unknown = Room(id: RoomId('!u:x'), client: client);
      expect(
        mailboxChoiceFor(
          room: unknown,
          mail: true,
          replyTo: replyIn(unknown),
          mailboxes: mailboxes,
        ),
        isNull,
      );
    });

    test('Kurzform nur, solange sie eindeutig ist', () {
      expect(mailboxShortLabel(denny, mailboxes), 'denny.preis');
      expect(
        mailboxShortLabel('denny@a.de', const ['denny@a.de', 'Denny@b.de']),
        'denny@a.de',
      );
    });
  });

  test('Hinweis in der Eingabe (das Postfach steht auf dem Knopf)', () {
    final de = L10nDe();
    expect(
      mailComposerHint(de, reply: false),
      'Neue Mail: erste Zeile ist der Betreff',
    );
    expect(mailComposerHint(de, reply: true), 'Antwort, ohne Betreff');
    expect(mailComposerHint(L10nEn(), reply: true), 'Reply, no subject needed');
  });

  test(
    'Kanal-Zeile nennt bei Mail das Gegenüber, das Postfach nur auf Wunsch',
    () {
      final de = L10nDe();
      final room = mailRoom(
        '!s:x',
        receiver: 'email:$denny',
        portal: 'contact:marvin@seithfamily.de',
      );
      expect(roomSubtitle(de, room, 'Marvin Seith'), 'marvin@seithfamily.de');
      expect(
        roomSubtitle(de, room, 'Marvin Seith', withMailbox: true),
        'marvin@seithfamily.de · $denny',
      );
      expect(
        roomSubtitle(de, Room(id: RoomId('!w:x'), client: client), 'Marvin'),
        'Marvin',
      );
    },
  );

  group('Kanäle mit mehreren Postfächern', () {
    ContactChat chat(Room room, {int ts = 0, ChatNetwork? network}) {
      room.lastEvent = Event(
        type: EventTypes.Message,
        content: {'msgtype': 'm.text', 'body': 'x'},
        eventId: EventId('\$${room.id}'),
        senderId: UserId('@x:family-price.de'),
        originServerTs: DateTime.fromMillisecondsSinceEpoch(ts),
        room: room,
      );
      return ContactChat(
        network: network ?? ChatNetwork.email,
        room: room,
        userId: '@email_x:family-price.de',
        name: 'Marvin',
      );
    }

    late final atDenny = chat(
      mailRoom('!a:x', receiver: 'email:$denny', portal: 'contact:m@x.de'),
      ts: 1,
    );
    late final atElena = chat(
      mailRoom('!b:x', receiver: 'email:$elena', portal: 'contact:M@X.de'),
      ts: 2,
    );
    late final other = chat(
      mailRoom('!c:x', receiver: 'email:$denny', portal: 'contact:o@x.de'),
    );
    late final whatsapp = chat(
      Room(id: RoomId('!w:x'), client: client),
      network: ChatNetwork.whatsapp,
    );

    test('ein Kontakt bei zwei Postfächern ist eine Zeile', () {
      final groups = channelGroups([atDenny, whatsapp, atElena, other]);
      expect(
        [
          for (final g in groups) [for (final c in g) c.room.id],
        ],
        [
          ['!a:x', '!b:x'],
          ['!w:x'],
          ['!c:x'],
        ],
      );
    });

    test('gewählt ist der offene Raum, sonst der neueste', () {
      final group = [atDenny, atElena];
      expect(channelOfGroup(group, current: '!a:x').room.id, '!a:x');
      expect(channelOfGroup(group).room.id, '!b:x');
    });

    test('das Postfach braucht es nur neben demselben Kontakt', () {
      final all = [atDenny, atElena, other, whatsapp];
      expect(mailboxNeeded(atDenny, all), isTrue);
      expect(mailboxNeeded(other, all), isFalse);
      expect(mailboxNeeded(whatsapp, all), isFalse);
    });
  });
}
