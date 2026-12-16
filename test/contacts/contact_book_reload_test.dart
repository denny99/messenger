import 'package:fluffychat/contacts/contact_book.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein neuer Kontakt im Adressbuch soll ohne Neustart der App ankommen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.deltastone.chat/contacts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var names = ['Anna'];
  var reads = 0;

  setUp(() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'status':
          return 'authorized';
        case 'getAll':
          reads++;
          return [
            for (final name in names) {'id': name, 'displayName': name},
          ];
        case 'createContact':
          names = [...names, 'Neu'];
          return 'Neu';
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> nativeSaysChanged() => messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall('changed')),
    (_) {},
  );

  test('liest neu, wenn das Adressbuch sich ändert', () async {
    ContactBook.watchChanges();
    await ContactBook.load(force: true);
    final before = reads;
    expect(ContactBook.cached!.entries.map((e) => e.displayName), ['Anna']);

    names = ['Anna', 'Bert'];
    await nativeSaysChanged();
    await nativeSaysChanged();
    await Future<void>.delayed(const Duration(milliseconds: 1000));

    expect(reads, before + 1, reason: 'zwei Meldungen, einmal gelesen');
    expect(ContactBook.cached!.entries.map((e) => e.displayName), [
      'Anna',
      'Bert',
    ]);
  });

  test('liest nach einem selbst angelegten Kontakt neu', () async {
    names = ['Anna'];
    await ContactBook.load(force: true);
    final loaded = ContactBook.loaded.value;

    await ContactBook.createContact(const ContactAddition());
    await Future<void>.delayed(const Duration(milliseconds: 1000));

    expect(ContactBook.cached!.entries.map((e) => e.displayName), [
      'Anna',
      'Neu',
    ]);
    expect(ContactBook.loaded.value, greaterThan(loaded));
  });
}
