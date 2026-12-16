import 'package:matrix/matrix.dart';

// Messenger: Weitergeleitet-Marke der WhatsApp-Bridge.
//
// mautrix-whatsapp (`pkg/msgconv/from-whatsapp.go`) schreibt weitergeleitete
// Nachrichten mit einer englischen Marke in den Inhalt:
// - Text, oder Medien mit Bildtext: `body` = "↷ Forwarded\n\n" + Text,
//   `formatted_body` = `<p data-mx-forwarded-notice><em>↷ Forwarded</em></p>`
//   + HTML des Texts.
// - Medien ohne Bildtext: `body` = "↷ Forwarded", `filename` = der echte
//   Dateiname, `formatted_body` = nur der Absatz mit der Marke.
// Die App zeigt stattdessen eine übersetzte Kopfzeile und den Inhalt ohne
// Marke. Die Muster hier erkennen Bridge-Ausgaben und bleiben daher fest im
// Code.

/// Text der Marke im `body` (von der Bridge, nicht übersetzt).
const forwardedNoticeText = '↷ Forwarded';

const _bodyPrefix = '$forwardedNoticeText\n\n';

/// Der Absatz mit der Marke am Anfang des `formatted_body`, samt folgendem
/// Leerraum.
final _noticeParagraph = RegExp(
  r'^\s*<p\b[^>]*\bdata-mx-forwarded-notice\b[^>]*>.*?</p>\s*',
  caseSensitive: false,
  dotAll: true,
);

/// [body] ohne die Marke, oder null, wenn [body] nicht genau mit der Marke
/// beginnt (allein oder gefolgt von einer Leerzeile).
String? _bodyWithoutNotice(String body) {
  if (body == forwardedNoticeText) return '';
  if (body.startsWith(_bodyPrefix)) return body.substring(_bodyPrefix.length);
  return null;
}

/// Ob [content] (Inhalt eines `m.room.message`) die Weiterleitungs-Marke der
/// WhatsApp-Bridge trägt.
///
/// Mit `formatted_body` entscheidet allein der Absatz
/// `<p data-mx-forwarded-notice>`; ohne HTML muss `body` genau mit
/// „↷ Forwarded“ beginnen, allein oder gefolgt von einer Leerzeile.
bool hasForwardedNotice(Map<String, Object?> content) {
  final formatted = content['formatted_body'];
  if (formatted is String) return _noticeParagraph.hasMatch(formatted);
  final body = content['body'];
  return body is String && _bodyWithoutNotice(body) != null;
}

/// [content] ohne die Weiterleitungs-Marke, oder null, wenn keine da ist.
///
/// - `formatted_body` verliert den Absatz mit der Marke; bleibt nichts übrig,
///   fallen `formatted_body` und `format` weg.
/// - `body` verliert „↷ Forwarded“ und die Leerzeile danach. Bei Medien ohne
///   Bildtext wird `body` der Dateiname aus `filename` (Matrix: `body` gleich
///   `filename` heißt „kein Bildtext“), sonst leer.
Map<String, Object?>? stripForwardedNotice(Map<String, Object?> content) {
  if (!hasForwardedNotice(content)) return null;
  final copy = Map<String, Object?>.of(content);

  final formatted = content['formatted_body'];
  if (formatted is String) {
    final rest = formatted.replaceFirst(_noticeParagraph, '');
    if (rest.trim().isEmpty) {
      copy
        ..remove('formatted_body')
        ..remove('format');
    } else {
      copy['formatted_body'] = rest;
    }
  }

  final body = content['body'];
  final restBody = body is String ? _bodyWithoutNotice(body) : null;
  if (restBody != null) {
    final filename = content['filename'];
    copy['body'] = restBody.isEmpty && filename is String ? filename : restBody;
  }
  return copy;
}

/// Kopie von [event] mit anderem [content]; alles andere bleibt gleich.
Event copyEventWithContent(Event event, Map<String, Object?> content) => Event(
  // Ein Event im Versand würde der Konstruktor womöglich als fehlgeschlagen
  // melden; für die Anzeige zählt der Status nicht.
  status: event.status.isSending ? EventStatus.sent : event.status,
  content: content,
  type: event.type,
  eventId: EventId(event.eventId),
  senderId: event.senderId,
  originServerTs: event.originServerTs,
  unsigned: event.unsigned,
  stateKey: event.stateKey,
  redacts: event.redacts,
  room: event.room,
);

extension ForwardedNoticeEvent on Event {
  /// Ob die WhatsApp-Bridge die Nachricht als weitergeleitet markiert hat
  /// ([hasForwardedNotice]).
  bool get isForwarded => _canBeForwarded && hasForwardedNotice(content);

  /// Dieses Event, oder eine Kopie ohne die Weiterleitungs-Marke
  /// ([stripForwardedNotice]).
  Event get withoutForwardedNotice {
    if (!_canBeForwarded) return this;
    final stripped = stripForwardedNotice(content);
    return stripped == null ? this : copyEventWithContent(this, stripped);
  }

  bool get _canBeForwarded =>
      type == EventTypes.Message || type == EventTypes.Sticker;
}
