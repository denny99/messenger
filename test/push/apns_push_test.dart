import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/utils/apns_push.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('App-ID je APNs-Umgebung, passend zu den Mustern in Sygnal', () {
    expect(pusherAppId('ABCDEF'), 'com.deltastone.chat-dev.ABCDEF');
    expect(
      pusherAppId('ABCDEF', sandbox: true),
      'com.deltastone.chat-dev-sandbox.ABCDEF',
    );
    // Das Produktionsmuster com.deltastone.chat-dev.* trifft die Sandbox nicht.
    expect(
      pusherAppId('X', sandbox: true).startsWith('com.deltastone.chat-dev.'),
      isFalse,
    );
  });

  test('App-ID höchstens 64 Zeichen', () {
    final id = pusherAppId('D' * 80, sandbox: true);
    expect(id.length, 64);
    expect(id, startsWith('com.deltastone.chat-dev-sandbox.DDD'));
  });

  test('default_payload: Alert mit mutable-content und client_name', () {
    final payload = apnsDefaultPayload(L10nDe(), 'messenger_1');
    final aps = payload['aps']! as Map;
    expect(aps['mutable-content'], 1);
    expect(aps['alert'], isA<Map>());
    expect((aps['alert'] as Map)['body'], 'Neue Nachricht');
    expect(payload['client_name'], 'messenger_1');
  });
}
