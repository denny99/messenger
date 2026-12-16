import 'dart:convert';

import 'package:fluffychat/networks/discord_login_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('discordUserToken', () {
    final id = base64Url.encode(utf8.encode('123456789012345678'));
    final token = '${id.replaceAll('=', '')}.GhIjKl.abcdefghijklmnopqrstuvwxyz';

    test('nimmt einen Nutzer-Token, auch mit Leerraum drumherum', () {
      expect(discordUserToken(token), token);
      expect(discordUserToken('  $token\n'), token);
    });

    test('lehnt Bot-Token, Bearer und anderes ab', () {
      expect(discordUserToken('Bot $token'), isNull);
      expect(discordUserToken('Bearer abc.def.ghi'), isNull);
      expect(discordUserToken('abc.def'), isNull);
      // Erster Teil ist keine Zahl.
      final word = base64Url.encode(utf8.encode('hallo'));
      expect(discordUserToken('$word.GhIjKl.abc'), isNull);
    });
  });
}
