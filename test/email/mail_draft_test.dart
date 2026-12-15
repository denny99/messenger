// ignore_for_file: depend_on_referenced_packages

import 'package:fake_async/fake_async.dart';
import 'package:fluffychat/networks/mail_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Client client;
  setUpAll(() async {
    // Ohne vodozemac (prepareTestClient braucht die native Bibliothek).
    client = Client(
      'mail_draft_test',
      database: await MatrixSdkDatabase.init(
        'mail_draft_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  Room room(String id, List<String> heroes) => Room(
    id: RoomId(id),
    client: client,
    summary: RoomSummary.fromJson({'m.heroes': heroes}),
  );

  Event mail(Room r, String id) => Event(
    type: EventTypes.Message,
    content: {'msgtype': 'm.text', 'body': 'x'},
    eventId: EventId(id),
    senderId: UserId('@email_alice:x'),
    originServerTs: DateTime(2026, 12, 15),
    room: r,
  );

  test('Inhalt: Text und optional die Mail, auf die er antwortet', () {
    expect(mailDraftContent('Hallo'), {'body': 'Hallo'});
    expect(mailDraftContent('', replyToEventId: ''), {'body': ''});
    expect(mailDraftContent('Hallo', replyToEventId: r'$m1'), {
      'body': 'Hallo',
      'reply_to': r'$m1',
    });
  });

  test('entprellt, schickt nur Änderungen, leert nur nach einem Entwurf', () {
    final mailRoom = room('!mail:x', ['@email_alice:x']);
    final sent = <(String, String?)>[];
    Future<void> send(Room r, String text, {Event? replyTo}) async =>
        sent.add((text, replyTo?.eventId));

    fakeAsync((async) {
      final sync = MailDraftSync(mailRoom, send: send);
      // Öffnen mit leerem Feld: kein Event.
      sync.update('');
      async.elapse(const Duration(seconds: 3));
      expect(sent, isEmpty);

      sync.update('H');
      sync.update('Ha');
      async.elapse(const Duration(seconds: 1));
      sync.update('Hallo');
      async.elapse(const Duration(seconds: 1));
      expect(sent, isEmpty, reason: 'noch innerhalb der 2 s');
      async.elapse(const Duration(seconds: 1));
      expect(sent, [('Hallo', null)]);

      // Gleicher Text noch einmal: nichts.
      sync.update('Hallo');
      async.elapse(const Duration(seconds: 3));
      expect(sent.length, 1);

      // Als Antwort auf eine Mail: neuer Bezug, neue Fassung.
      sync.update('Hallo', replyTo: mail(mailRoom, r'$m1'));
      async.elapse(const Duration(seconds: 3));
      expect(sent.last, ('Hallo', r'$m1'));

      // Feld geleert (nur Leerraum): Entwurf löschen.
      sync.update('  ');
      async.elapse(const Duration(seconds: 3));
      expect(sent.last, ('', null));

      // Getippt und gesendet: die wartende Fassung geht nicht mehr raus.
      sync.update('Neue Mail');
      sync.sent();
      async.elapse(const Duration(seconds: 3));
      expect(sent.length, 3);

      // Verlassen des Chats schickt eine wartende Fassung sofort.
      sync.update('Später weiter');
      sync.dispose();
      async.flushMicrotasks();
      expect(sent.last, ('Später weiter', null));
    });
  });

  test('in anderen Chats passiert nichts', () {
    final waRoom = room('!wa:x', ['@whatsapp_49170:x']);
    final sent = <String>[];
    fakeAsync((async) {
      final sync = MailDraftSync(
        waRoom,
        send: (r, text, {replyTo}) async => sent.add(text),
      );
      sync.update('Hallo');
      async.elapse(const Duration(seconds: 3));
      sync.dispose();
      async.flushMicrotasks();
    });
    expect(sent, isEmpty);
  });
}
