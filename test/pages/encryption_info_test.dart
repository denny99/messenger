import 'package:fluffychat/pages/chat/encryption_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Bridge-Bots und Ghosts zählen nicht, echte Menschen schon', () {
    for (final id in [
      '@whatsappbot:family-price.de',
      '@emailbot:family-price.de',
      '@whatsapp_lid-28402719449306:family-price.de',
      '@signal_0b1c:family-price.de',
    ]) {
      expect(isBridgeUser(id), isTrue, reason: id);
    }
    expect(isBridgeUser('@marvin:family-price.de'), isFalse);
    expect(isBridgeUser('@denny:family-price.de'), isFalse);
  });
}
