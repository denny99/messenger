import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Namensschlüssel ohne Netz-Zusatz, Umlaute gefaltet', () {
    expect(contactNameKey('Jörg Müller (WA)'), 'jorg muller');
    expect(contactNameKey('Joerg  Mueller'), 'jorg muller');
    expect(contactNameKey('Anna-Lena (Signal)'), 'anna lena');
  });

  test(
    'Gruppen verschmelzen, abgelehnte Paare greifen in beide Richtungen',
    () {
      final merges = ContactMerges.empty
          .withGroup({'ab:anna', '@whatsapp_49157:x'})
          .withGroup({'@signal_1:x', '@discord_2:x'})
          .withGroup({'@whatsapp_49157:x', '@signal_1:x'})
          .withRejected([('ab:anna', '@googlechat_3:x')]);
      expect(merges.groups, hasLength(1));
      expect(merges.groups.single, hasLength(4));
      expect(
        merges.isRejected({'@googlechat_3:x'}, {'ab:anna', '@y:x'}),
        isTrue,
      );
      expect(merges.isRejected({'@googlechat_3:x'}, {'@y:x'}), isFalse);
      expect(merges.toJson()['rejected'], [
        ['ab:anna', '@googlechat_3:x'],
      ]);
    },
  );
}
