/// Messenger: App-Symbol nach Saison (Einstellungen → Design, unter dem Saison-Look).
///
/// - iPhone: wechselt das Symbol auf dem Home-Bildschirm über die öffentliche API `setAlternateIconName` zu
///   `AppIcon-<saison>` (ios/Runner/AppDelegate.swift, SeasonIconPlugin). iOS bestätigt jeden Wechsel mit einem
///   Hinweis; darum folgt das Symbol nur dem Kalender, nie der Szenen-Auswahl der Vorschau, und wechselt nur,
///   wenn die App aktiv ist.
/// - Mac: setzt das Dock-Symbol zur Laufzeit (macos/Runner/MainFlutterWindow.swift, registerSeasonIconChannel).
///   Ist die App beendet, zeigen Dock und Finder das normale Symbol.
/// - Linux: setzt das Tray-Symbol und (nur unter X11) das Fenstersymbol (linux/runner/desktop_channels.cc). Unter
///   Wayland nimmt der Compositor das Fenstersymbol aus der Desktop-Datei, GTK 3 kann es dort nicht setzen.
/// - Andere Plattformen: nichts.
///
/// Die Bilder erzeugt assets/logo/seasons/gen.py.
library;

import 'dart:async';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';

abstract final class SeasonIcon {
  @visibleForTesting
  static const channel = MethodChannel('com.deltastone.chat/app_icon');

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  static bool get enabled => AppSettings.seasonIcon.value;

  /// Welche Saison das Symbol zeigt: die des Kalenders am Tag von [now], wenn Saison-Look und Saison-Symbol an
  /// sind; sonst null für das normale Symbol.
  static Season? seasonOf({
    required bool lookOn,
    required bool iconOn,
    required DateTime now,
  }) => lookOn && iconOn ? seasonFor(now) : null;

  /// Die Saison des Symbols nach den aktuellen Einstellungen.
  static Season? at(DateTime now) =>
      seasonOf(lookOn: SeasonLook.enabled, iconOn: enabled, now: now);

  static Future<void> setEnabled(bool on) async {
    await AppSettings.seasonIcon.setItem(on);
    await apply();
  }

  static AppLifecycleListener? _lifecycle;

  /// Beim Start, nach dem Laden der Einstellungen: setzt das Symbol und folgt danach dem Saison-Look und jedem
  /// Wechsel in den Vordergrund (dabei kann sich die Saison geändert haben).
  static void start() {
    if (!supported || _lifecycle != null) return;
    SeasonLook.changes.addListener(_applyLater);
    _lifecycle = AppLifecycleListener(onResume: _applyLater);
    _applyLater();
  }

  static void _applyLater() => unawaited(apply());

  /// Was die native Seite zuletzt bestätigt hat; [_confirmed] false heißt: noch nichts.
  static String? _shown;
  static bool _confirmed = false;
  static Future<void> _queue = Future.value();

  /// Schickt das Symbol für [now] (sonst jetzt) an die native Seite, wenn es sich von dem zuletzt bestätigten
  /// unterscheidet. Aufrufe laufen nacheinander, damit iOS nicht zwei Wechsel gleichzeitig sieht.
  static Future<void> apply({DateTime? now}) {
    if (!supported) return Future.value();
    return _queue = _queue.then((_) => _send(now ?? DateTime.now()));
  }

  static Future<void> _send(DateTime now) async {
    final id = at(now)?.name;
    if (_confirmed && id == _shown) return;
    try {
      // true: das Symbol ist jetzt [id]. false: gerade nicht möglich (iOS: App nicht aktiv), beim nächsten
      // Wechsel in den Vordergrund noch einmal.
      final done = await channel.invokeMethod<bool>('setSeasonIcon', id);
      if (done == true) {
        _shown = id;
        _confirmed = true;
      }
    } catch (e, s) {
      Logs().w('[SeasonIcon] setSeasonIcon($id) failed', e, s);
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _shown = null;
    _confirmed = false;
    _queue = Future.value();
    if (_lifecycle != null) {
      SeasonLook.changes.removeListener(_applyLater);
      _lifecycle!.dispose();
      _lifecycle = null;
    }
  }
}
