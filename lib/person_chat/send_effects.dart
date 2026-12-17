// Messenger (Effekte): kurze Effekte über dem Chat, wie die Bildschirm-
// effekte von iMessage. Passt der Text einer Nachricht zu einem Anlass
// („Alles Gute“, „Frohes Neues“, 🎄 …), spielt über dem Personen-Chat
// einmal ein Effekt (Konfetti, Feuerwerk, Schnee …), für die eigene
// Nachricht gleich nach dem Senden und für eine fremde, sobald sie live
// ankommt. Die Auslöser stehen je Sprache in den ARB-Dateien
// (`sendEffectTriggers…`, Wendungen mit `|` getrennt), dazu Emojis, die in
// jeder Sprache gelten. Gezeichnet wird in send_effect_overlay.dart.

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/l10n/l10n_en.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

/// Die Anlässe, in der Reihenfolge, in der sie bei gleich langen Treffern
/// gewinnen.
enum SendEffect {
  birthday(Duration(milliseconds: 3200), ['🎂', '🥳', '🎈', '🎁']),
  newYear(Duration(milliseconds: 3600), ['🎆', '🎇', '🍾']),
  christmas(Duration(milliseconds: 3400), ['🎄', '🎅', '🤶', '⛄']),
  easter(Duration(milliseconds: 3200), ['🐣', '🐰', '🐇', '🥚']),
  love(Duration(milliseconds: 3000), ['❤', '😍', '💕', '🥰', '💖', '💘']),
  congrats(Duration(milliseconds: 3000), ['🎉', '🎊', '🏆', '🥇']),
  thanks(Duration(milliseconds: 2600), ['🙏']),
  goodLuck(Duration(milliseconds: 3000), ['🍀', '🤞']),
  getWell(Duration(milliseconds: 3000), ['🤒', '🤧', '🤕', '🩹']),
  cheers(Duration(milliseconds: 3000), ['🍻', '🥂']),
  halloween(Duration(milliseconds: 3200), ['🎃', '👻', '🦇']),
  lasers(Duration(milliseconds: 2800), []);

  /// Wie lange der Effekt läuft.
  final Duration duration;

  /// Emojis, die in jeder Sprache auslösen (ohne Variantenzeichen U+FE0F).
  final List<String> emoji;

  const SendEffect(this.duration, this.emoji);
}

/// Die Wendungen für [effect] aus [l10n], mit `|` getrennt.
String sendEffectPhrases(L10n l10n, SendEffect effect) => switch (effect) {
  SendEffect.birthday => l10n.sendEffectTriggersBirthday,
  SendEffect.newYear => l10n.sendEffectTriggersNewYear,
  SendEffect.christmas => l10n.sendEffectTriggersChristmas,
  SendEffect.easter => l10n.sendEffectTriggersEaster,
  SendEffect.love => l10n.sendEffectTriggersLove,
  SendEffect.congrats => l10n.sendEffectTriggersCongrats,
  SendEffect.thanks => l10n.sendEffectTriggersThanks,
  SendEffect.goodLuck => l10n.sendEffectTriggersGoodLuck,
  SendEffect.getWell => l10n.sendEffectTriggersGetWell,
  SendEffect.cheers => l10n.sendEffectTriggersCheers,
  SendEffect.halloween => l10n.sendEffectTriggersHalloween,
  SendEffect.lasers => l10n.sendEffectTriggersLasers,
};

/// Der Name von [effect] für die Einstellungen.
String sendEffectName(L10n l10n, SendEffect effect) => switch (effect) {
  SendEffect.birthday => l10n.sendEffectNameBirthday,
  SendEffect.newYear => l10n.sendEffectNameNewYear,
  SendEffect.christmas => l10n.sendEffectNameChristmas,
  SendEffect.easter => l10n.sendEffectNameEaster,
  SendEffect.love => l10n.sendEffectNameLove,
  SendEffect.congrats => l10n.sendEffectNameCongrats,
  SendEffect.thanks => l10n.sendEffectNameThanks,
  SendEffect.goodLuck => l10n.sendEffectNameGoodLuck,
  SendEffect.getWell => l10n.sendEffectNameGetWell,
  SendEffect.cheers => l10n.sendEffectNameCheers,
  SendEffect.halloween => l10n.sendEffectNameHalloween,
  SendEffect.lasers => l10n.sendEffectNameLasers,
};

/// Ob [effect] beim Senden und Empfangen spielt: alle Effekte an und dieser
/// nicht einzeln aus (Einstellungen → Chat → Effekte). „Effekt abspielen“
/// im Nachrichtenmenü fragt das nicht, das ist ein ausdrücklicher Wunsch.
bool sendEffectOn(SendEffect effect) =>
    AppSettings.chatEffects.value &&
    !AppSettings.chatEffectsOff.value.contains(effect.name);

/// Findet den Anlass eines Texts. Eine Wendung zählt nur als ganzes Wort
/// (kein Buchstabe, keine Ziffer davor oder dahinter), Groß- und
/// Kleinschreibung egal, beliebig viel Leerraum zwischen den Wörtern.
/// Passen mehrere, gewinnt die längste Wendung („Herzlichen Glückwunsch zum
/// Geburtstag“ ist Geburtstag, nicht Glückwunsch), bei gleicher Länge der
/// frühere Anlass. Emojis zählen nur, wenn keine Wendung passt.
class SendEffectMatcher {
  final List<({SendEffect effect, RegExp pattern, int length})> _phrases;

  SendEffectMatcher._(this._phrases);

  /// Wendungen aus allen [l10ns] (doppelte nur einmal).
  factory SendEffectMatcher(Iterable<L10n> l10ns) {
    final seen = <String>{};
    final phrases = <({SendEffect effect, RegExp pattern, int length})>[];
    for (final effect in SendEffect.values) {
      for (final l10n in l10ns) {
        for (final raw in sendEffectPhrases(l10n, effect).split('|')) {
          final words = raw.trim().toLowerCase().split(RegExp(r'\s+'))
            ..removeWhere((w) => w.isEmpty);
          if (words.isEmpty) continue;
          final phrase = words.join(' ');
          if (!seen.add('${effect.name}|$phrase')) continue;
          final body = words.map(RegExp.escape).join(r'\s+');
          phrases.add((
            effect: effect,
            pattern: RegExp(
              '(?<![\\p{L}\\p{N}_])$body(?![\\p{L}\\p{N}_])',
              caseSensitive: false,
              unicode: true,
            ),
            length: phrase.length,
          ));
        }
      }
    }
    return SendEffectMatcher._(phrases);
  }

  static final _cache = <String, SendEffectMatcher>{};

  /// Wendungen der Sprache von [l10n] und immer auch die englischen; für
  /// jede Sprache nur einmal gebaut.
  static SendEffectMatcher of(L10n l10n) => _cache.putIfAbsent(
    l10n.localeName,
    () => SendEffectMatcher([l10n, if (l10n.localeName != 'en') L10nEn()]),
  );

  SendEffect? match(String text) {
    if (text.trim().isEmpty) return null;
    final lower = text.toLowerCase();
    SendEffect? best;
    var bestLength = 0;
    for (final phrase in _phrases) {
      if (phrase.length > bestLength && phrase.pattern.hasMatch(lower)) {
        best = phrase.effect;
        bestLength = phrase.length;
      }
    }
    if (best != null) return best;
    final plain = text.replaceAll('️', '');
    for (final effect in SendEffect.values) {
      if (effect.emoji.any(plain.contains)) return effect;
    }
    return null;
  }
}

/// Der Anlass von [event]: Text, Emote oder Sticker (nach seiner
/// Beschreibung), ohne zitierte Antwort. Bearbeitungen, Hinweise von Bots
/// und gelöschte Nachrichten zählen nicht.
SendEffect? sendEffectOf(Event event, SendEffectMatcher matcher) {
  if (event.redacted) return null;
  if (event.relationshipType == RelationshipTypes.edit) return null;
  switch (event.type) {
    case EventTypes.Sticker:
      return matcher.match(event.body);
    case EventTypes.Message:
      if (event.messageType != MessageTypes.Text &&
          event.messageType != MessageTypes.Emote) {
        return null;
      }
      return matcher.match(
        event.calcUnlocalizedBody(hideReply: true, plaintextBody: true),
      );
    default:
      return null;
  }
}

/// Wie alt eine Nachricht höchstens sein darf, damit sie beim Ankommen noch
/// einen Effekt bekommt (nicht nach Stunden im Hintergrund).
const sendEffectMaxAge = Duration(minutes: 2);

/// Das Ereignis, das eben an [index] in [timeline] eingefügt wurde, wenn es
/// live ankam (`Timeline.onInsert`): ganz oben (nur fehlgeschlagene davor),
/// jung genug und nicht die erste Seite eines leeren Verlaufs.
Event? liveInsertedEvent(Timeline timeline, int index, {DateTime? now}) {
  final events = timeline.events;
  if (index < 0 || index >= events.length || events.length < 2) return null;
  for (var i = 0; i < index; i++) {
    if (!events[i].status.isError) return null;
  }
  final event = events[index];
  final age = (now ?? DateTime.now()).difference(event.originServerTs);
  if (age > sendEffectMaxAge) return null;
  return event;
}

/// Ein Abspielen: [effect] mit einer eigenen Nummer, die auch die Zufalls-
/// werte der Teilchen bestimmt.
@immutable
class SendEffectRun {
  final SendEffect effect;
  final int serial;

  const SendEffectRun(this.effect, this.serial);
}

/// Was die Fläche über dem Chat abspielen soll. Jede Nachricht spielt ihren
/// Effekt höchstens einmal ([play] mit `key`).
class SendEffectController extends ChangeNotifier {
  final _played = <String>{};
  SendEffectRun? _current;
  var _serial = 0;

  SendEffectRun? get current => _current;

  /// Spielt [effect]; mit [key] (Event-ID oder Transaktions-ID) nur, wenn er
  /// für diesen Schlüssel noch nicht lief. `true`, wenn er startet.
  bool play(SendEffect effect, {Iterable<String?> keys = const []}) {
    final known = keys.whereType<String>().toList();
    if (known.any(_played.contains)) return false;
    _played.addAll(known);
    _current = SendEffectRun(effect, ++_serial);
    notifyListeners();
    return true;
  }

  /// Merkt [keys] als gespielt, ohne etwas zu zeigen.
  void markPlayed(Iterable<String?> keys) =>
      _played.addAll(keys.whereType<String>());

  /// Der laufende Effekt ist zu Ende.
  void finished(SendEffectRun run) {
    if (_current == run) _current = null;
  }
}
