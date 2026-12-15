// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecentStickersStore {
  // Messenger: der Kern steckt in [RecentItemsStore], den auch die
  // zuletzt benutzten GIFs nutzen.
  static const _items = RecentItemsStore(
    keyPrefix: 'chat.fluffy.recent_stickers.',
    isValid: _isMxc,
  );

  static List<String> read(SharedPreferences store, String? userId) =>
      _items.read(store, userId);

  static Future<void> add(
    SharedPreferences store,
    String? userId,
    Uri stickerUrl,
  ) => _items.add(store, userId, stickerUrl.toString());

  static bool _isMxc(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'mxc' &&
        uri.host.isNotEmpty &&
        uri.pathSegments.isNotEmpty;
  }
}

/// Messenger: zuletzt Benutztes je Matrix-Konto im Gerätespeicher, neuestes
/// zuerst, ohne Doppelte, höchstens [maxItems] (aus upstream-PR #3482
/// herausgelöst).
class RecentItemsStore {
  final String keyPrefix;
  final int maxItems;
  final bool Function(String item) isValid;

  const RecentItemsStore({
    required this.keyPrefix,
    required this.isValid,
    this.maxItems = 30,
  });

  List<String> read(SharedPreferences store, String? userId) {
    final key = _keyForUser(userId);
    if (key == null) return const [];

    try {
      return _normalize(store.getStringList(key) ?? const []);
    } catch (error, stackTrace) {
      Logs().w(
        'Unable to read recent items from local storage',
        error,
        stackTrace,
      );
      return const [];
    }
  }

  Future<void> add(SharedPreferences store, String? userId, String item) async {
    final key = _keyForUser(userId);
    if (key == null || !isValid(item)) return;

    try {
      final updated = read(store, userId).where((i) => i != item).toList();
      updated.insert(0, item);
      await store.setStringList(
        key,
        updated.take(maxItems).toList(growable: false),
      );
    } catch (error, stackTrace) {
      Logs().w('Unable to persist recent item', error, stackTrace);
    }
  }

  String? _keyForUser(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return '$keyPrefix$userId';
  }

  List<String> _normalize(Iterable<String> stored) {
    final normalized = <String>[];
    final seen = <String>{};

    for (final item in stored) {
      if (!isValid(item) || !seen.add(item)) continue;
      normalized.add(item);
      if (normalized.length == maxItems) break;
    }

    return normalized;
  }
}
