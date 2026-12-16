// Messenger: mehrere Anhänge mit Text in einem Mail-Chat als eine Mail.
//
// Matrix kennt nur eine Datei je Event. Schickt man in einem Mail-Chat zwei
// Bilder und Text, entstünden daraus drei Events und bei der Mail-Bridge
// (matrimail, kontakte.patch) drei Mails. Die App fasst ein Senden deshalb
// zusammen:
//
// - der getippte Text wird die Bildunterschrift der letzten Datei (`body`,
//   der Dateiname bleibt in `filename`), kein eigenes Text-Event;
// - jede Datei trägt unter [mailBatchContentKey] dieselbe Kennung, ihre
//   Stelle und die Zahl der Teile:
//
//   {"com.deltastone.mail.batch": {"id": "<Kennung>", "index": 0, "count": 2}}
//
// Die Bridge sammelt die Teile und schickt eine Mail mit allen Anhängen und
// dem Text. Eine Antwort (m.in_reply_to) steht auf dem ersten Teil. Mit nur
// einem Teil gibt es keine Marke; das ist ohnehin eine Mail.

/// Schlüssel der Marke im Inhalt jedes Teils (wertet nur die Mail-Bridge aus).
const mailBatchContentKey = 'com.deltastone.mail.batch';

/// Die Marke für Teil [index] (ab 0) von [count] Teilen mit der Kennung
/// [id]; null bei nur einem Teil.
Map<String, Object>? mailBatchPart({
  required String id,
  required int index,
  required int count,
}) => count < 2 ? null : {'id': id, 'index': index, 'count': count};

/// Der Text, der in einem Mail-Chat unter die letzte Datei kommt: der
/// getippte Text, auch bei mehreren Dateien. Null ohne Text und bei einem
/// /befehl (der geht weiter als eigene Nachricht).
String? mailBatchCaption(String text) {
  final caption = text.trim();
  if (caption.isEmpty || caption.startsWith('/')) return null;
  return caption;
}
