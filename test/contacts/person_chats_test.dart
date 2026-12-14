import 'dart:convert';

import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Personen-Schlüssel: kleinste Matrix-ID, URL-sicher', () {
    final key = personChatKey([
      '@whatsapp_49157:x.de',
      '@signal_abc:x.de',
      '@discord_1:x.de',
    ]);
    expect(key, isNot(contains('=')));
    expect(key, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
    expect(
      utf8.decode(base64Url.decode(base64Url.normalize(key))),
      '@discord_1:x.de',
    );
    // Reihenfolge egal.
    expect(
      personChatKey(['@signal_abc:x.de', '@discord_1:x.de']),
      personChatKey(['@discord_1:x.de', '@signal_abc:x.de']),
    );
  });

  test('Räume einer Person werden an der Stelle ihres ersten Raums '
      'zu einem Eintrag', () {
    final people = {'wa-anna': 'Anna', 'sig-anna': 'Anna', 'dc-bob': 'Bob'};
    final entries = collapseByPerson<String, String>([
      'gruppe',
      'sig-anna',
      'dc-bob',
      'notiz',
      'wa-anna',
    ], (room) => people[room]);
    expect(entries, ['gruppe', 'Anna', 'Bob', 'notiz']);
  });
}
