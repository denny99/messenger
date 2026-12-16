import 'dart:convert';
import 'dart:io';

import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mengen: „1 Chats ausgewählt“ und „Höchstens 1 Personen“ waren falsch.
void main() {
  final de = L10nDe();
  final en = L10nEn();

  test('Stichproben de mit 1 und 2', () {
    expect(de.newGroupChatsSelected(1), '1 Chat ausgewählt');
    expect(de.newGroupChatsSelected(2), '2 Chats ausgewählt');
    expect(de.newGroupAtMostPeople(1), 'Höchstens eine Person.');
    expect(de.newGroupAtMostPeople(2), 'Höchstens 2 Personen.');
    expect(de.appMenuUnreadChats(1), '1 ungelesener Chat');
    expect(de.appMenuUnreadChats(2), '2 ungelesene Chats');
    expect(de.appMenuMoreChats(1), '… und 1 weiterer');
    expect(de.appMenuMoreChats(2), '… und 2 weitere');
    expect(de.countChats(1), '1 Chat');
    expect(de.countChats(2), '2 Chats');
    expect(de.numUsersTyping(1), '1 Mitglied schreibt …');
    expect(de.numUsersTyping(2), '2 Mitglieder schreiben …');
    expect(de.countUnverifiedDevices(1), '1 unbestätigtes Gerät im Chat.');
    expect(de.networkAccountsAllConnected(1), '1 Konto, verbunden');
    expect(de.networkAccountsAllConnected(2), '2 Konten, alle verbunden');
    expect(
      de.notificationUnreadChatsTicker('Omnigram', 1),
      'Omnigram: 1 ungelesener Chat',
    );
    expect(de.contactsMergeAllMessage(1), startsWith('1 Vorschlag wird'));
  });

  test('Stichproben en mit 1 und 2', () {
    expect(en.newGroupChatsSelected(1), '1 chat selected');
    expect(en.newGroupChatsSelected(2), '2 chats selected');
    expect(en.countChats(1), '1 chat');
    expect(en.countChats(2), '2 chats');
    expect(en.loadCountMoreParticipants(1), 'Load 1 more participant');
    expect(en.loadCountMoreParticipants(2), 'Load 2 more participants');
    expect(
      en.thereAreCountUsersBlocked(1),
      'Right now there is 1 user blocked.',
    );
    expect(
      en.thereAreCountUsersBlocked(2),
      'Right now there are 2 users blocked.',
    );
    expect(en.newGroupFieldTooShort('Name', 1), 'Name: at least 1 character.');
    expect(en.newGroupFieldTooShort('Name', 2), 'Name: at least 2 characters.');
    expect(
      en.notificationUnreadChatsTicker('Omnigram', 2),
      'Omnigram: 2 unread chats',
    );
  });

  test('jeder Plural in de und en hat einen Zweig für eins', () {
    for (final lang in ['de', 'en']) {
      final arb =
          jsonDecode(File('lib/l10n/intl_$lang.arb').readAsStringSync())
              as Map<String, Object?>;
      for (final MapEntry(:key, :value) in arb.entries) {
        if (key.startsWith('@') || value is! String) continue;
        if (!value.contains(', plural,')) continue;
        expect(
          RegExp(r'(=1|one)\s*\{').hasMatch(value),
          isTrue,
          reason: '$lang/$key: $value',
        );
      }
    }
  });
}
