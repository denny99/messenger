import 'package:matrix/matrix.dart';

/// Messenger („An Claude“): Nachrichten, die man im Menü an Claude gibt.
///
/// Die Liste liegt in den Account-Daten des Matrix-Kontos, so kommt ein
/// Eintrag vom Handy auch in der Mac-App an, deren MCP-Server Claude liest
/// (Werkzeuge `claude_inbox` und `claude_inbox_done`). Erledigtes nimmt Claude
/// selbst heraus.
class ClaudeInbox {
  static const accountDataType = 'de.deltastone.claude_inbox';

  /// Account-Daten dürfen nicht beliebig groß werden (ein Event höchstens
  /// 64 KiB): wenige Einträge, langer Text gekürzt. Den ganzen Text holt
  /// Claude bei Bedarf über `read_messages`.
  static const maxItems = 20;
  static const maxTextLength = 6000;

  static List<ClaudeInboxItem> items(Client client) {
    final raw = client.accountData[accountDataType]?.content['items'];
    if (raw is! List) return [];
    return [
      for (final item in raw)
        if (item is Map) ClaudeInboxItem.fromJson(item.cast<String, Object?>()),
    ];
  }

  /// Legt [item] vorn an; dieselbe Nachricht steht nur einmal drin.
  static Future<void> add(Client client, ClaudeInboxItem item) async {
    final list = [
      item,
      ...items(client).where((i) => i.eventId != item.eventId),
    ].take(maxItems).toList();
    await _save(client, list);
  }

  /// Nimmt die Einträge mit diesen IDs heraus; gibt zurück, wie viele es waren.
  static Future<int> remove(Client client, Set<String> ids) async {
    final before = items(client);
    final after = before.where((i) => !ids.contains(i.id)).toList();
    if (after.length != before.length) await _save(client, after);
    return before.length - after.length;
  }

  static Future<void> _save(Client client, List<ClaudeInboxItem> list) =>
      client.setAccountData(client.userID!, accountDataType, {
        'items': [for (final i in list) i.toJson()],
      });
}

/// Link, der Claude öffnet: am Mac eine neue Claude-Code-Sitzung in der
/// Desktop-App, am Handy eine neue Code-Sitzung in der Claude-App, jeweils mit
/// [item] als vorausgefülltem Auftrag (nicht gesendet; Ordner bzw. Repo wählt
/// man dort). Claude kürzt `q` bei etwa 14 000 Zeichen; der Text hier ist
/// höchstens [ClaudeInbox.maxTextLength] lang.
Uri claudeLinkFor(ClaudeInboxItem item) {
  final prompt = StringBuffer()
    ..writeln(
      'Nachricht aus dem Messenger (Chat „${item.chat}“, von ${item.sender}, '
      '${item.sentAt.toLocal().toIso8601String().substring(0, 16).replaceFirst('T', ' ')}):',
    )
    ..writeln()
    ..writeln(item.text);
  if (item.truncated) {
    prompt
      ..writeln()
      ..writeln(
        '(gekürzt; den ganzen Text hat das Messenger-MCP: claude_inbox, Eintrag ${item.id})',
      );
  }
  // Leerzeichen als %20, nicht als „+“ wie bei queryParameters.
  return Uri.parse(
    'claude://code/new?q=${Uri.encodeComponent(prompt.toString().trimRight())}',
  );
}

class ClaudeInboxItem {
  final String id;
  final String roomId;
  final String eventId;
  final String chat;
  final String sender;
  final DateTime sentAt;
  final DateTime addedAt;
  final String text;
  final bool truncated;

  const ClaudeInboxItem({
    required this.id,
    required this.roomId,
    required this.eventId,
    required this.chat,
    required this.sender,
    required this.sentAt,
    required this.addedAt,
    required this.text,
    this.truncated = false,
  });

  factory ClaudeInboxItem.ofEvent(
    Event event, {
    required String chat,
    required String sender,
    required String text,
    DateTime? now,
  }) {
    final added = now ?? DateTime.now();
    final cut = text.length > ClaudeInbox.maxTextLength;
    return ClaudeInboxItem(
      id: '${added.millisecondsSinceEpoch}',
      roomId: event.room.id,
      eventId: event.eventId,
      chat: chat,
      sender: sender,
      sentAt: event.originServerTs,
      addedAt: added,
      text: cut ? text.substring(0, ClaudeInbox.maxTextLength) : text,
      truncated: cut,
    );
  }

  factory ClaudeInboxItem.fromJson(Map<String, Object?> json) =>
      ClaudeInboxItem(
        id: '${json['id']}',
        roomId: '${json['room_id']}',
        eventId: '${json['event_id']}',
        chat: '${json['chat'] ?? ''}',
        sender: '${json['sender'] ?? ''}',
        sentAt: DateTime.fromMillisecondsSinceEpoch(
          (json['sent_at'] as num?)?.toInt() ?? 0,
        ),
        addedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['added_at'] as num?)?.toInt() ?? 0,
        ),
        text: '${json['text'] ?? ''}',
        truncated: json['truncated'] == true,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'room_id': roomId,
    'event_id': eventId,
    'chat': chat,
    'sender': sender,
    'sent_at': sentAt.millisecondsSinceEpoch,
    'added_at': addedAt.millisecondsSinceEpoch,
    'text': text,
    if (truncated) 'truncated': true,
  };
}
