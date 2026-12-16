import 'package:flutter/foundation.dart';

/// Kennzeichen des Browsers, der auf dem Gerät üblich ist. Mit dem der
/// eingebetteten Webansicht lehnen Anbieter wie Google die Anmeldung gern ab
/// („Browser nicht sicher“).
String get browserUserAgent => switch (defaultTargetPlatform) {
  TargetPlatform.iOS =>
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 '
        'Mobile/15E148 Safari/604.1',
  // So kürzt Chrome sein Kennzeichen auf jedem Android-Gerät.
  TargetPlatform.android =>
    'Mozilla/5.0 (Linux; Android 10; K) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 '
        'Mobile Safari/537.36',
  _ =>
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 '
        'Safari/605.1.15',
};
