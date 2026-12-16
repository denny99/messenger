import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/pages/new_group/group_home.dart';
import 'package:fluffychat/pages/new_group/group_home_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

NetworkSpec _spec(String slug) =>
    networkSpecs.firstWhere((s) => (s.slug ?? s.bridge.asset) == slug);

ContactPerson _person(String id, String name) => ContactPerson.fromEntry(
  ContactBookEntry(id: id, displayName: name, phones: [], emails: []),
);

void main() {
  group('Kanal gewechselt', () {
    final anna = _person('1', 'Anna');
    final bob = _person('2', 'Bob');

    test('wer auch im neuen Netz ist, bleibt, mit der neuen Identität', () {
      final selected = [
        GroupCandidate(userId: '@whatsapp_1:x', name: 'Anna', person: anna),
        GroupCandidate(userId: '@whatsapp_2:x', name: 'Bob', person: bob),
      ];
      final annaSignal = GroupCandidate(
        userId: '@signal_a:x',
        name: 'Anna',
        // Neu gebaut (anderes Objekt), aber derselbe Adressbuch-Eintrag.
        person: _person('1', 'Anna'),
      );
      final result = keepReachable(selected, [annaSignal]);
      expect(result.kept, [annaSignal]);
      expect(result.dropped.map((u) => u.name), ['Bob']);
    });

    test('ohne Person zählt die gleiche ID', () {
      const matrixUser = GroupCandidate(userId: '@carl:x', name: 'Carl');
      final result = keepReachable(
        [matrixUser],
        [const GroupCandidate(userId: '@carl:x', name: 'Carl')],
      );
      expect(result.kept.single.userId, '@carl:x');
      expect(result.dropped, isEmpty);
      expect(keepReachable([matrixUser], const []).dropped.single.name, 'Carl');
    });
  });

  testWidgets('Kanal steht als Auswahl mit den wählbaren Netzen', (
    tester,
  ) async {
    final whatsapp = GroupHome(
      network: ChatNetwork.whatsapp,
      spec: _spec('whatsapp'),
    );
    GroupHome? picked;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: GroupChannelField(
            homes: [GroupHome.matrix, whatsapp],
            selected: GroupHome.matrix,
            loading: false,
            onChanged: (h) => picked = h,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Kanal'), findsOneWidget);
    expect(find.text('Matrix'), findsOneWidget);
    await tester.tap(find.text('Matrix'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(whatsapp.spec!.label).last);
    await tester.pumpAndSettle();
    expect(picked, whatsapp);
  });
}
