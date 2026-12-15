// Messenger: Entwürfe in Mail-Chats.
//
// Was man in einem Mail-Chat tippt und nicht abschickt, legt die Mail-Bridge
// (matrimail, kontakte.patch) als Entwurf im Postfach ab (Ordner Entwürfe
// bzw. Gmail-Entwürfe). Die App schickt dafür das Event
// [mailDraftEventType] in den Raum des Mail-Chats:
//
//   {"body": "<Text>", "reply_to": "$<event_id>"}   // reply_to optional
//
// Kein m.room.message: kein Client zeigt es als Nachricht, es löst keinen
// Push aus und die Bridge spiegelt es nicht. Je Chat gibt es genau einen
// Entwurf; jede neue Fassung ersetzt die alte, ein leerer Text löscht ihn.
// Sendet man die Nachricht, löscht die Bridge den Entwurf selbst. Fassungen,
// die älter sind als die gesendete Nachricht, verwirft sie (Server-Zeit).
//
// Einhängen in die Eingabe: [MailDraftSync] (entprellt, nur Mail-Chats).
import 'dart:async';

import 'package:fluffychat/networks/room_display_name.dart';
import 'package:matrix/matrix.dart';

/// Event-Typ der Entwürfe (wertet nur die Mail-Bridge aus).
const mailDraftEventType = 'com.deltastone.mail.draft';

/// Inhalt des Entwurfs-Events. Leerer [text] heißt: Entwurf löschen.
/// [replyToEventId]: die Mail im Chat, auf die der Entwurf antwortet (wie
/// eine Antwort beim Senden: „Re: …“ und Bezug auf diese Mail). Ohne wird
/// es eine neue Mail, die erste Zeile ist der Betreff.
Map<String, Object> mailDraftContent(String text, {String? replyToEventId}) => {
  'body': text,
  if (replyToEventId != null && replyToEventId.isNotEmpty)
    'reply_to': replyToEventId,
};

/// Speichert [text] als Entwurf des Mail-Chats [room] im Postfach; leerer
/// Text löscht den Entwurf. Tut in anderen Chats nichts.
///
/// Jeder Aufruf ist ein Event im Raum und ein Zugriff auf das Postfach:
/// nicht bei jedem Tastendruck aufrufen, sondern entprellt (etwa 2 s nach
/// dem letzten Tippen, und beim Verlassen des Chats sofort), siehe
/// [MailDraftSync]. Nach dem Senden nicht mehr aufrufen (ein noch
/// wartender Aufruf ist abzubrechen); die Bridge löscht den Entwurf dann
/// selbst.
///
/// Fehler (offline, Raum nicht beschreibbar) werden nur protokolliert: ein
/// Entwurf darf das Tippen nie stören.
Future<void> saveMailDraft(Room room, String text, {Event? replyTo}) async {
  if (!isEmailConversation(room)) return;
  try {
    await room.sendEvent(
      mailDraftContent(
        text,
        replyToEventId: replyTo?.roomId == room.id ? replyTo?.eventId : null,
      ),
      type: mailDraftEventType,
      displayPendingEvent: false,
    );
  } catch (e, s) {
    Logs().w('Mail-Entwurf ließ sich nicht speichern', e, s);
  }
}

/// Entprellt die Entwürfe eines Mail-Chats für die Eingabe.
///
/// ```dart
/// final draft = MailDraftSync(room);           // beim Öffnen des Chats
/// draft.update(controller.text, replyTo: reply); // bei jeder Änderung
/// draft.sent();                                // nach dem Senden
/// draft.dispose();                             // beim Verlassen (speichert sofort)
/// ```
///
/// Schickt nur, wenn sich Text oder Antwort-Bezug seit dem letzten Mal
/// geändert haben, und ein leeres Feld nur, wenn vorher ein Entwurf
/// geschickt wurde (Öffnen eines Chats erzeugt so kein Event).
class MailDraftSync {
  MailDraftSync(
    this.room, {
    this.delay = const Duration(seconds: 2),
    MailDraftSender? send,
  }) : _send = send ?? _defaultSend;

  final Room room;
  final Duration delay;
  final MailDraftSender _send;

  Timer? _timer;
  String _pendingText = '';
  Event? _pendingReplyTo;
  bool _dirty = false;
  String _lastText = '';
  String? _lastReplyTo;

  static Future<void> _defaultSend(Room room, String text, {Event? replyTo}) =>
      saveMailDraft(room, text, replyTo: replyTo);

  /// Der Text im Eingabefeld hat sich geändert.
  void update(String text, {Event? replyTo}) {
    if (!isEmailConversation(room)) return;
    _pendingText = text;
    _pendingReplyTo = replyTo;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  /// Schickt eine wartende Fassung sofort.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_dirty) return;
    _dirty = false;
    final text = _pendingText.trim().isEmpty ? '' : _pendingText;
    final replyTo = text.isEmpty ? null : _pendingReplyTo?.eventId;
    if (text == _lastText && replyTo == _lastReplyTo) return;
    _lastText = text;
    _lastReplyTo = replyTo;
    await _send(room, text, replyTo: text.isEmpty ? null : _pendingReplyTo);
  }

  /// Die Nachricht wurde gesendet: wartende Fassung verwerfen. Den Entwurf
  /// im Postfach löscht die Bridge beim Senden selbst.
  void sent() {
    _timer?.cancel();
    _timer = null;
    _dirty = false;
    _pendingText = '';
    _pendingReplyTo = null;
    _lastText = '';
    _lastReplyTo = null;
  }

  /// Beim Verlassen des Chats: wartende Fassung sofort schicken.
  Future<void> dispose() => flush();
}

/// Schickt eine Fassung (in Tests ersetzbar).
typedef MailDraftSender =
    Future<void> Function(Room room, String text, {Event? replyTo});
