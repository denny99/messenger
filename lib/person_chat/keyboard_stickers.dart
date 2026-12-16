import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Messenger (Eingabe): Sticker, Memoji und Genmoji aus der iPhone-Tastatur.
///
/// Flutter nimmt am iPhone nur Text von der Tastatur. Der native Teil
/// (`KeyboardStickerBridge` in ios/Runner/AppDelegate.swift) meldet dem
/// Eingabefeld von Flutter, dass es Bild-Glyphen annimmt, fängt sie ab und
/// schickt sie als PNG über [KeyboardStickers.channelName]. Hier gehen sie an
/// das Eingabefeld, das gerade den Fokus hat (der Personen-Chat schickt sie
/// als Sticker).
class KeyboardSticker {
  const KeyboardSticker({
    required this.png,
    required this.width,
    required this.height,
    required this.description,
  });

  /// Das Bild als PNG, mit Transparenz.
  final Uint8List png;

  /// Größe des Bildes in Pixeln.
  final int width;
  final int height;

  /// Beschreibung von iOS (bei Genmoji der Text, aus dem es entstand),
  /// sonst „Sticker“.
  final String description;

  /// Liest die Argumente des Kanals; `null`, wenn etwas fehlt.
  static KeyboardSticker? fromMap(Object? args) {
    if (args is! Map) return null;
    final png = args['png'];
    final w = args['w'];
    final h = args['h'];
    if (png is! Uint8List || png.isEmpty) return null;
    if (w is! int || h is! int || w <= 0 || h <= 0) return null;
    final description = args['description'];
    return KeyboardSticker(
      png: png,
      width: w,
      height: h,
      description: description is String && description.trim().isNotEmpty
          ? description.trim()
          : 'Sticker',
    );
  }

  /// Anzeigegröße für `info.w` und `info.h` des Stickers: die längere Seite
  /// 256, wie bei Stickern aus Paketen (settings_emotes.dart).
  ({int w, int h}) get displaySize {
    if (width >= height) {
      return (w: 256, h: (256 * height / width).round().clamp(1, 256));
    }
    return (w: (256 * width / height).round().clamp(1, 256), h: 256);
  }
}

typedef KeyboardStickerHandler = Future<void> Function(KeyboardSticker sticker);

/// Verteilt die Sticker aus der Tastatur an das Eingabefeld mit dem Fokus.
/// Ein Feld meldet sich mit seinem [FocusNode] an ([register]); hat ein
/// anderes Feld den Fokus (etwa eine Suche), geht der Sticker verloren statt
/// in einen Chat.
abstract final class KeyboardStickers {
  static const channelName = 'com.deltastone.messenger/keyboard_sticker';
  static const _channel = MethodChannel(channelName);
  static final _handlers = <FocusNode, KeyboardStickerHandler>{};
  static bool _listening = false;

  static void register(FocusNode focus, KeyboardStickerHandler handler) {
    _handlers[focus] = handler;
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler(_onCall);
  }

  static void unregister(FocusNode focus) => _handlers.remove(focus);

  /// Das Feld, an das ein Sticker geht, wenn [focus] den Fokus hat.
  @visibleForTesting
  static KeyboardStickerHandler? handlerFor(FocusNode? focus) =>
      focus == null ? null : _handlers[focus];

  static Future<Object?> _onCall(MethodCall call) async {
    if (call.method != 'sticker') {
      throw MissingPluginException('Unbekannte Methode ${call.method}');
    }
    final sticker = KeyboardSticker.fromMap(call.arguments);
    final handler = handlerFor(FocusManager.instance.primaryFocus);
    if (sticker == null || handler == null) return false;
    // Nicht warten: der Vertrauens-Dialog kann offen bleiben.
    unawaited(handler(sticker));
    return true;
  }
}
