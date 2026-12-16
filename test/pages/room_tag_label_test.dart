import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:fluffychat/pages/chat_list/chat_swipe_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Archiv-Tag in der Sprache der App, eigene Tags wie gespeichert', () {
    expect(kArchiveTag, 'u.Archiv'); // Raumdaten, nie übersetzen
    expect(roomTagLabel(L10nDe(), kArchiveTag), 'Archiv');
    expect(roomTagLabel(L10nEn(), kArchiveTag), 'Archive');
    expect(roomTagLabel(L10nEn(), 'u.Familie'), 'Familie');
  });
}
