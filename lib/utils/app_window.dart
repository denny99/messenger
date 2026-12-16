import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';
import 'package:matrix/matrix.dart';

/// Messenger: das Fenster unter Linux nach vorn holen.
///
/// Schließen blendet das Fenster unter Linux nur aus (wie am Mac, wo die App
/// im Dock bleibt), damit Sync und Mitteilungen weiterlaufen. Ein Klick auf
/// eine Mitteilung muss es darum selbst zurückholen; das erledigt
/// linux/runner/desktop_channels.cc über diesen Kanal. Auf den anderen
/// Plattformen bringt das System die App selbst nach vorn.
abstract final class AppWindow {
  static const _channel = MethodChannel('com.deltastone.chat/window');

  /// Zeigt das Fenster und gibt ihm den Fokus.
  static Future<void> show() async {
    if (!PlatformInfos.isLinux) return;
    try {
      await _channel.invokeMethod<void>('show');
    } catch (e, s) {
      Logs().w('Fenster nicht nach vorn geholt', e, s);
    }
  }
}
