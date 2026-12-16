/// Einstellungen des Saison-Looks (Einstellungen → Design) und welche Saison gerade gilt.
library;

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:flutter/foundation.dart';

abstract final class SeasonLook {
  /// Wert von [AppSettings.seasonPreview] für „nach dem Kalender“.
  static const auto = 'auto';

  static final _changes = _Changes();

  /// Meldet jede Änderung der beiden Einstellungen, damit der Chat sofort neu zeichnet.
  static Listenable get changes => _changes;

  static bool get enabled => AppSettings.seasonLook.value;

  /// `auto` oder der Name einer [Season], wie `/saison <id>` bei ds-seasons.
  static String get preview => AppSettings.seasonPreview.value;

  /// Die fest gewählte Saison, null bei `auto` (oder einem unbekannten Wert).
  static Season? get previewSeason => Season.values.asNameMap()[preview];

  static Future<void> setEnabled(bool on) async {
    await AppSettings.seasonLook.setItem(on);
    _changes.notify();
  }

  static Future<void> setPreview(String value) async {
    await AppSettings.seasonPreview.setItem(value);
    _changes.notify();
  }

  /// Die Saison, die der Look zeigt: die gewählte, sonst die des Kalenders am Tag von [now].
  static Season seasonAt(DateTime now) => previewSeason ?? seasonFor(now);
}

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Name einer Saison in der Sprache der App.
String seasonLabel(L10n l10n, Season season) => switch (season) {
  Season.newyear => l10n.seasonNewyear,
  Season.winter => l10n.seasonWinter,
  Season.spring => l10n.seasonSpring,
  Season.easter => l10n.seasonEaster,
  Season.summer => l10n.seasonSummer,
  Season.autumn => l10n.seasonAutumn,
  Season.halloween => l10n.seasonHalloween,
  Season.christmas => l10n.seasonChristmas,
};
