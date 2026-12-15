import 'package:fluffychat/claude_inbox/claude_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

ClaudeInboxItem _item({
  String text = 'Run failed: Release',
  bool cut = false,
}) => ClaudeInboxItem(
  id: '1',
  roomId: '!r:example.org',
  eventId: r'$e',
  chat: 'GitHub',
  sender: 'notifications',
  sentAt: DateTime(2026, 12, 15, 9, 5),
  addedAt: DateTime(2026, 12, 15, 9, 6),
  text: text,
  truncated: cut,
);

void main() {
  test('Eintrag übersteht JSON hin und zurück', () {
    final back = ClaudeInboxItem.fromJson(_item(cut: true).toJson());
    expect(back.eventId, r'$e');
    expect(back.chat, 'GitHub');
    expect(back.sentAt, DateTime(2026, 12, 15, 9, 5));
    expect(back.truncated, isTrue);
  });

  test('Link öffnet eine neue Claude-Code-Sitzung mit dem Text', () {
    final link = claudeLinkFor(_item(text: 'a b & c'));
    expect(link.scheme, 'claude');
    expect(link.toString(), startsWith('claude://code/new?q='));
    expect(link.toString(), isNot(contains('+')));
    final q = link.queryParameters['q']!;
    expect(q, contains('Chat „GitHub“, von notifications, 2026-12-15 09:05'));
    expect(q, endsWith('a b & c'));
  });

  test('Gekürzter Text verweist auf die Inbox', () {
    final q = claudeLinkFor(_item(cut: true)).queryParameters['q']!;
    expect(q, contains('claude_inbox, Eintrag 1'));
  });
}
