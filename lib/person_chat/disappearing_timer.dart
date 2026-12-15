// Messenger: selbstlöschende Nachrichten je Raum.
//
// Die mautrix-bridgev2-Bridges lesen den Raumzustand
// `com.beeper.disappearing_timer` (Inhalt `{"type": "after_send"|"after_read",
// "timer": <ms>}`, aus: `{}`) und stellen den Timer im Netz um; WhatsApp und
// Signal zeigen dem Kontakt die Änderung an. Was ein Raum kann, steht in
// `com.beeper.room_features` (Zustandsschlüssel = Bridge) unter
// `disappearing_timer` (`types`, optional `timers` in ms):
// - WhatsApp: `after_send`, nur 24 h, 7 T, 90 T.
// - Signal: `after_read`, jeder Wert.
// - Mail, Steam, TeamSpeak, Zuhause: nichts (kein Eintrag).

import 'package:matrix/matrix.dart';

const disappearingTimerStateType = 'com.beeper.disappearing_timer';
const roomFeaturesStateType = 'com.beeper.room_features';

const _afterSend = 'after_send';
const _afterRead = 'after_read';

/// Die Werte, die die App anbietet (wie WhatsApp).
enum DisappearingPreset {
  off(Duration.zero, 'Aus'),
  hours24(Duration(hours: 24), '24 Stunden'),
  days7(Duration(days: 7), '7 Tage'),
  days90(Duration(days: 90), '90 Tage');

  final Duration duration;
  final String label;

  const DisappearingPreset(this.duration, this.label);

  /// „nach …“: 24 Stunden, 7 Tagen, 90 Tagen.
  String get dativeLabel => days >= 2 ? '${label}n' : label;

  /// Für die Einstellung: Tage, 24 Stunden = 1, aus = 0.
  int get days => duration.inDays;

  static DisappearingPreset ofDays(int days) => values.firstWhere(
    (p) => p.days == days,
    orElse: () => DisappearingPreset.days90,
  );

  static DisappearingPreset? ofDuration(Duration? duration) {
    for (final p in values) {
      if (p.duration == (duration ?? Duration.zero)) return p;
    }
    return null;
  }
}

/// Was die Bridge eines Raums für selbstlöschende Nachrichten erlaubt.
class DisappearingCapability {
  /// `after_send`, `after_read` …
  final List<String> types;

  /// Erlaubte Timer, `null` = jeder Wert.
  final List<Duration>? timers;

  /// Einzelchat (Raumfunktionen-ID endet auf `+dm`).
  final bool isDirect;

  const DisappearingCapability({
    required this.types,
    this.timers,
    this.isDirect = false,
  });

  /// Aus dem Inhalt eines `com.beeper.room_features`-Zustands; `null`, wenn die
  /// Bridge dort keine selbstlöschenden Nachrichten anbietet.
  static DisappearingCapability? fromRoomFeatures(
    Map<String, Object?> content,
  ) {
    final dt = content['disappearing_timer'];
    if (dt is! Map) return null;
    final types = [
      for (final t in (dt['types'] as List?) ?? const [])
        if (t is String && t.isNotEmpty) t,
    ];
    if (types.isEmpty) return null;
    final rawTimers = dt['timers'];
    final id = content['id'];
    return DisappearingCapability(
      types: types,
      timers: rawTimers is List
          ? [
              for (final t in rawTimers)
                if (t is num) Duration(milliseconds: t.toInt()),
            ]
          : null,
      isDirect: id is String && id.endsWith('+dm'),
    );
  }

  /// Der Typ, den die App setzt: wie im Netz (WhatsApp nach dem Senden,
  /// Signal nach dem Lesen).
  String get type => types.contains(_afterSend)
      ? _afterSend
      : types.contains(_afterRead)
      ? _afterRead
      : types.first;

  bool supports(Duration timer) =>
      timer == Duration.zero || timers == null || timers!.contains(timer);

  /// Die Werte, die das Menü anbietet: „Aus“ und die erlaubten Vorgaben.
  List<DisappearingPreset> get presets => [
    for (final p in DisappearingPreset.values)
      if (supports(p.duration)) p,
  ];
}

/// Fähigkeit aus allen `com.beeper.room_features`-Zuständen (einer je Bridge).
DisappearingCapability? disappearingCapabilityFrom(
  Iterable<Map<String, Object?>> roomFeatures,
) {
  for (final content in roomFeatures) {
    final cap = DisappearingCapability.fromRoomFeatures(content);
    if (cap != null) return cap;
  }
  return null;
}

DisappearingCapability? disappearingCapabilityOf(Room room) =>
    disappearingCapabilityFrom(
      (room.states[roomFeaturesStateType]?.values ?? const []).map(
        (e) => e.content,
      ),
    );

/// Der eingestellte Timer aus dem Inhalt von `com.beeper.disappearing_timer`,
/// `null` = aus.
Duration? parseDisappearingTimer(Map<String, Object?>? content) {
  if (content == null) return null;
  final type = content['type'];
  final timer = content['timer'];
  if (type is! String || type.isEmpty || timer is! num || timer <= 0) {
    return null;
  }
  return Duration(milliseconds: timer.toInt());
}

Duration? disappearingTimerOf(Room room) =>
    parseDisappearingTimer(room.getState(disappearingTimerStateType)?.content);

/// Inhalt für `com.beeper.disappearing_timer`; aus = `{}` wie bei bridgev2.
Map<String, Object?> buildDisappearingTimerContent(
  DisappearingCapability cap,
  Duration timer,
) {
  if (timer <= Duration.zero) return {};
  return {'type': cap.type, 'timer': timer.inMilliseconds};
}

/// Vorauswahl im Menü: der eingestellte Wert, wenn er angeboten wird, sonst
/// der Standard aus den Einstellungen, sonst der längste angebotene.
DisappearingPreset disappearingPreselection(
  List<DisappearingPreset> presets, {
  required Duration? current,
  required DisappearingPreset standard,
}) {
  final cur = DisappearingPreset.ofDuration(current);
  if (current != null && cur != null && presets.contains(cur)) return cur;
  if (presets.contains(standard)) return standard;
  return presets.last;
}

/// Kurzform für den Hinweis im Chatkopf: „90 Tage“, „24 Std“, „30 Min“.
/// Tage ausgeschrieben, „90 T“ war nicht zu verstehen.
String disappearingShortLabel(Duration timer) {
  if (timer.inDays >= 2 && timer.inHours % 24 == 0) {
    return '${timer.inDays} Tage';
  }
  if (timer.inHours >= 1 && timer.inMinutes % 60 == 0) {
    return '${timer.inHours} Std';
  }
  if (timer.inMinutes >= 1 && timer.inSeconds % 60 == 0) {
    return '${timer.inMinutes} Min';
  }
  return '${timer.inSeconds} s';
}

/// Tooltip zum Hinweis im Chatkopf: „Nachrichten verschwinden nach 90 Tagen“.
String disappearingTooltip(Duration timer) {
  String unit(int n, String one, String many) => '$n ${n == 1 ? one : many}';
  final String after;
  if (timer.inDays >= 2 && timer.inHours % 24 == 0) {
    after = unit(timer.inDays, 'Tag', 'Tagen');
  } else if (timer.inHours >= 1 && timer.inMinutes % 60 == 0) {
    after = unit(timer.inHours, 'Stunde', 'Stunden');
  } else if (timer.inMinutes >= 1 && timer.inSeconds % 60 == 0) {
    after = unit(timer.inMinutes, 'Minute', 'Minuten');
  } else {
    after = unit(timer.inSeconds, 'Sekunde', 'Sekunden');
  }
  return 'Nachrichten verschwinden nach $after';
}

/// Text der Rückfrage vor dem Umstellen: der Kontakt sieht die Änderung im Netz.
String disappearingConfirmText({
  required String name,
  required String network,
  required bool isDirect,
  required DisappearingPreset choice,
}) {
  final who = isDirect ? name : 'Alle in „$name“';
  final sees = isDirect ? 'sieht' : 'sehen';
  if (choice == DisappearingPreset.off) {
    return '$who $sees in $network, dass du selbstlöschende Nachrichten '
        'ausgeschaltet hast. Neue Nachrichten bleiben dann wieder erhalten.';
  }
  return '$who $sees in $network, dass du selbstlöschende Nachrichten '
      'eingeschaltet hast (${choice.label}). Neue Nachrichten verschwinden '
      'dann nach ${choice.dativeLabel} – auch bei '
      '${isDirect ? name : 'den anderen'}.';
}

/// „WhatsApp“, „WhatsApp und Signal“, „WhatsApp, Signal und Telegram“.
String joinGermanList(List<String> items) => switch (items) {
  [] => '',
  [final one] => one,
  _ => '${items.sublist(0, items.length - 1).join(', ')} und ${items.last}',
};

/// Die Dauern, die jeder der Kanäle kann (Reihenfolge wie [DisappearingPreset]).
List<DisappearingPreset> commonDisappearingPresets(
  List<DisappearingCapability> caps,
) => [
  for (final p in DisappearingPreset.values)
    if (caps.every((c) => c.presets.contains(p))) p,
];

/// Der gemeinsame Timer aller Kanäle; null, wenn er sich unterscheidet.
/// Aus zählt als [Duration.zero].
Duration? commonDisappearingTimer(List<Duration?> timers) {
  final all = {for (final t in timers) t ?? Duration.zero};
  return all.length == 1 ? all.single : null;
}
