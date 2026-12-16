import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/bridge_invite_push_rules.dart';
import 'package:fluffychat/pages/settings_notifications/chat_push_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PushRule _rule(
  String id, {
  bool enabled = true,
  List<Object?> actions = const [],
}) => PushRule(actions: actions, default$: false, enabled: enabled, ruleId: id);

void main() {
  group('chatPushRulesOf', () {
    test('nimmt stumme Chats und „nur Erwähnungen“, sonst nichts', () {
      final rules = PushRuleSet(
        override: [
          _rule('.m.rule.master', enabled: false),
          _rule('!stumm'),
          _rule('!aus', enabled: false),
          _rule(bridgeInviteRuleId('whatsapp')),
          _rule('encrypted_wakeup.!erw', actions: ['notify']),
        ],
        room: [
          _rule('!erw'),
          _rule('!stumm'),
          _rule('!laut', actions: ['notify']),
        ],
      );
      expect(chatPushRulesOf(rules), [
        const ChatPushRule('!stumm', PushRuleKind.override),
        const ChatPushRule('!erw', PushRuleKind.room),
      ]);
      expect(chatPushRulesOf(rules).map((rule) => rule.state), [
        PushRuleState.dontNotify,
        PushRuleState.mentionsOnly,
      ]);
    });

    test('ohne Regeln leer', () {
      expect(chatPushRulesOf(null), isEmpty);
      expect(chatPushRulesOf(PushRuleSet()), isEmpty);
    });

    test('erkennt Chat- und Bridge-Regeln an der ID', () {
      expect(isChatPushRule(_rule('!abc:family-price.de')), isTrue);
      expect(isChatPushRule(_rule('.m.rule.message')), isFalse);
      expect(isBridgeInviteRuleId(bridgeInviteRuleId('bot')), isTrue);
      expect(isBridgeInviteRuleId('.m.rule.invite_for_me'), isFalse);
    });
  });

  late Client client;

  setUpAll(() async {
    client = Client(
      'chat_push_rules_test',
      database: await MatrixSdkDatabase.init(
        'chat_push_rules_test',
        database: await databaseFactoryFfi.openDatabase(':memory:'),
        sqfliteFactory: databaseFactoryFfi,
      ),
    );
  });

  testWidgets('Chat, den es nicht mehr gibt, ohne Raum-ID', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: ChatPushRuleTile(
            client: client,
            rule: const ChatPushRule(
              '!weg:family-price.de',
              PushRuleKind.override,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Chat gibt es nicht mehr'), findsOneWidget);
    expect(find.text('Stumm'), findsOneWidget);
    expect(find.textContaining('!weg'), findsNothing);
    expect(find.byTooltip('Wieder normal melden'), findsOneWidget);
  });
}
