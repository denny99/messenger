import 'dart:convert';

import 'package:fluffychat/utils/apns_push.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('apnsPushkey: Hex-Token wird Base64 der 32 Bytes', () {
    const hex =
        'f7d73771fd35e3c79d71aebd7bdd396bc69af5ceb8ef9ef77376dce3cd9e7f66';
    final key = apnsPushkey(hex);
    final bytes = base64.decode(key);
    expect(bytes.length, 32);
    // So rechnet Sygnal zurück: base64.b64decode(pushkey).hex()
    final back = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(back, hex);
  });

  test('apnsPushkey: Großbuchstaben und Leerzeichen stören nicht', () {
    expect(apnsPushkey('<0A FF 10>'), base64.encode([0x0a, 0xff, 0x10]));
  });
}
