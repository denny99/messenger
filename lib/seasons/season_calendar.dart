/// Saison-Look nach dem Kalender, mit denselben Regeln wie die Mod ds-seasons.
///
/// Feiertage gehen vor die Jahreszeit um sie herum: Silvester 28.12.–2.1., Ostern Gründonnerstag bis Ostermontag,
/// Halloween 24.–31.10., Weihnachten 15.11.–27.12.; sonst Winter (Januar, Februar), Frühling (März bis Mai), Sommer
/// (Juni bis August) und Herbst (September bis 14.11.). Es zählt das lokale Datum des Geräts.
library;

enum Season {
  newyear,
  winter,
  spring,
  easter,
  summer,
  autumn,
  halloween,
  christmas,
}

/// Ostersonntag eines Jahres nach dem gregorianischen Kalender (anonymer Algorithmus), als UTC-Datum.
DateTime easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = (h + l - 7 * m + 114) % 31 + 1;
  return DateTime.utc(year, month, day);
}

/// Welcher Look zu einem Tag gehört; nur Jahr, Monat und Tag von [localDate] zählen.
Season seasonFor(DateTime localDate) {
  final month = localDate.month;
  final day = localDate.day;
  if ((month == 12 && day >= 28) || (month == 1 && day <= 2)) {
    return Season.newyear;
  }
  if (month == 12 || (month == 11 && day >= 15)) return Season.christmas;
  // In UTC gerechnet, damit eine Zeitumstellung die Tagesdifferenz nicht verschiebt.
  final today = DateTime.utc(localDate.year, month, day);
  final fromEaster = today.difference(easterSunday(localDate.year)).inDays;
  if (fromEaster >= -3 && fromEaster <= 1) return Season.easter;
  if (month == 10 && day >= 24) return Season.halloween;
  if (month <= 2) return Season.winter;
  if (month <= 5) return Season.spring;
  if (month <= 8) return Season.summer;
  return Season.autumn;
}

/// Pfad des Hintergrundbilds unter `assets/seasons/` für Saison, Hell/Dunkel und Hoch-/Querformat.
String seasonAsset(Season s, {required bool dark, required bool landscape}) =>
    'assets/seasons/${s.name}_${dark ? 'dark' : 'light'}_'
    '${landscape ? 'landscape' : 'portrait'}.webp';
