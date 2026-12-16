import 'dart:async';

import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/utils/permission_queue.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('com.deltastone.chat/contacts');

  test('Die nächste Frage wartet auf die Antwort zum Adressbuch', () async {
    final answer = Completer<bool>();
    messenger.setMockMethodCallHandler(channel, (call) => answer.future);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    var asked = false;
    final contacts = ContactBook.requestAccess();
    final notifications = permissionQueue.synchronized(() => asked = true);
    await pumpEventQueue();
    expect(asked, isFalse);

    answer.complete(true);
    expect(await contacts, isTrue);
    await notifications;
    expect(asked, isTrue);
  });
}
