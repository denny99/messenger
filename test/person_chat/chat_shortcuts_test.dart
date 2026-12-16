import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/chat_shortcuts.dart';
import 'package:fluffychat/person_chat/chat_shortcuts_view.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ChatShortcut? of(
    LogicalKeyboardKey key, {
    bool primary = true,
    bool shift = false,
    bool control = false,
    bool option = false,
    bool inputEmpty = true,
    bool arrowsFree = true,
    bool hovering = false,
  }) => chatShortcutOf(
    key,
    primary: primary,
    shift: shift,
    control: control,
    option: option,
    inputEmpty: inputEmpty,
    arrowsFree: arrowsFree,
    hovering: hovering,
  );

  group('Chat', () {
    test('⌘⌫ nur bei leerem Eingabefeld, ⇧⌘⌫ immer', () {
      expect(of(LogicalKeyboardKey.backspace), ChatShortcut.deleteChat);
      expect(of(LogicalKeyboardKey.backspace, inputEmpty: false), isNull);
      expect(
        of(LogicalKeyboardKey.backspace, shift: true, inputEmpty: false),
        ChatShortcut.deleteChat,
      );
      expect(of(LogicalKeyboardKey.backspace, primary: false), isNull);
    });

    test('⇧⌘U, ⌃⌘A, ⇧⌘M', () {
      expect(of(LogicalKeyboardKey.keyU, shift: true), ChatShortcut.toggleRead);
      expect(of(LogicalKeyboardKey.keyA, control: true), ChatShortcut.archive);
      expect(of(LogicalKeyboardKey.keyM, shift: true), ChatShortcut.mute);
      // ⌘A (alles markieren), ⌘M (Fenster ins Dock) bleiben frei.
      expect(of(LogicalKeyboardKey.keyA), isNull);
      expect(of(LogicalKeyboardKey.keyM), isNull);
      expect(of(LogicalKeyboardKey.keyU), isNull);
    });

    test('⌘↑/⌘↓ nur, wenn sie keinen Cursor bewegen', () {
      expect(of(LogicalKeyboardKey.arrowUp), ChatShortcut.replyOlder);
      expect(of(LogicalKeyboardKey.arrowDown), ChatShortcut.replyNewer);
      expect(of(LogicalKeyboardKey.arrowUp, arrowsFree: false), isNull);
    });
  });

  group('Nachricht unter der Maus', () {
    test('⌘R, ⇧⌘C, ⇧⌘F, ⌥⌘⌫', () {
      expect(
        of(LogicalKeyboardKey.keyR, hovering: true),
        ChatShortcut.replyToHovered,
      );
      expect(
        of(LogicalKeyboardKey.keyC, shift: true, hovering: true),
        ChatShortcut.copyHovered,
      );
      expect(
        of(LogicalKeyboardKey.keyF, shift: true, hovering: true),
        ChatShortcut.forwardHovered,
      );
      expect(
        of(LogicalKeyboardKey.backspace, option: true, hovering: true),
        ChatShortcut.deleteHovered,
      );
    });

    test('ohne Nachricht unter der Maus nichts', () {
      expect(of(LogicalKeyboardKey.keyR), isNull);
      expect(of(LogicalKeyboardKey.keyC, shift: true), isNull);
      expect(of(LogicalKeyboardKey.keyF, shift: true), isNull);
      expect(of(LogicalKeyboardKey.backspace, option: true), isNull);
      // ⌥⌘⌫ löscht nie den Chat.
      expect(
        of(LogicalKeyboardKey.backspace, option: true, inputEmpty: true),
        isNull,
      );
    });

    test('⌘⌫ meint auch über einer Nachricht den Chat', () {
      expect(
        of(LogicalKeyboardKey.backspace, hovering: true),
        ChatShortcut.deleteChat,
      );
    });
  });

  group('nextReplyTarget (neueste zuerst)', () {
    bool same(String a, String b) => a == b;
    const items = ['neu', 'mitte', 'alt'];

    test('⌘↑ beginnt bei der neuesten und geht zurück', () {
      expect(
        nextReplyTarget<String>(items, null, older: true, same: same),
        'neu',
      );
      expect(nextReplyTarget(items, 'neu', older: true, same: same), 'mitte');
      expect(nextReplyTarget(items, 'alt', older: true, same: same), 'alt');
    });

    test('⌘↓ geht vor und endet an der neuesten', () {
      expect(nextReplyTarget(items, 'alt', older: false, same: same), 'mitte');
      expect(nextReplyTarget(items, 'neu', older: false, same: same), isNull);
      expect(
        nextReplyTarget<String>(items, null, older: false, same: same),
        isNull,
      );
    });

    test('leere Liste', () {
      expect(
        nextReplyTarget<String>([], null, older: true, same: same),
        isNull,
      );
    });
  });

  group('Anzeige', () {
    late L10n l10n;
    setUpAll(() async => l10n = await lookupL10n(const Locale('de')));

    test('Mac-Zeichen in der Reihenfolge ⌃⌥⇧⌘', () {
      String? mac(ChatShortcut s) =>
          chatShortcutHints[s]!.label(l10n, apple: true);
      expect(mac(ChatShortcut.deleteChat), '⌘⌫');
      expect(mac(ChatShortcut.toggleRead), '⇧⌘U');
      expect(mac(ChatShortcut.archive), '⌃⌘A');
      expect(mac(ChatShortcut.deleteHovered), '⌥⌘⌫');
    });

    test('sonst mit Strg, ohne ⌥-Kürzel', () {
      String? other(ChatShortcut s) =>
          chatShortcutHints[s]!.label(l10n, apple: false);
      expect(other(ChatShortcut.toggleRead), 'Strg+Umschalt+U');
      expect(other(ChatShortcut.archive), 'Strg+Alt+A');
      expect(other(ChatShortcut.deleteChat), 'Strg+Rücktaste');
      expect(other(ChatShortcut.deleteHovered), isNull);
    });

    test('jedes Kürzel hat eine Anzeige', () {
      for (final s in ChatShortcut.values) {
        expect(chatShortcutHints[s], isNotNull, reason: s.name);
      }
    });

    test('nur am Desktop sichtbar', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(shortcutLabelOf(l10n, ChatShortcut.toggleRead), isNull);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(shortcutLabelOf(l10n, ChatShortcut.toggleRead), '⇧⌘U');
    });

    test('Übersicht: ↩ nur, wenn Enter sendet', () {
      List<String> meanings(bool send) => [
        for (final section in chatShortcutSections(l10n, sendOnEnter: send))
          for (final (_, meaning) in section.rows) meaning,
      ];
      expect(meanings(true), contains('Senden'));
      expect(meanings(false), isNot(contains('Senden')));
      expect(meanings(true), contains('Antworten'));
    });
  });
}
