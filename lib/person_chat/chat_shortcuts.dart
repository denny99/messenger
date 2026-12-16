import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Messenger: Tastenkürzel im Personen-Chat, am Mac und iPad mit ⌘, sonst
/// mit Strg. Die Belegung folgt Mail und WhatsApp am Mac.
///
/// Für den offenen Chat (die Chatliste hat keine Tastatur-Auswahl):
///
/// | Kürzel  | Wirkung                                                     |
/// |---------|-------------------------------------------------------------|
/// | ⌘⌫      | Chat löschen, nur bei leerem Eingabefeld (sonst löscht ⌘⌫   |
/// |         | wie gewohnt bis zum Zeilenanfang)                           |
/// | ⇧⌘⌫     | Chat löschen, immer                                         |
/// | ⇧⌘U     | gelesen/ungelesen; ungelesen schließt den Chat              |
/// | ⌃⌘A     | archivieren (schließt den Chat) / zurückholen               |
/// | ⇧⌘M     | stumm / wieder laut                                         |
/// | ⌘↑ / ⌘↓ | Antwort auf die vorige / nächste Nachricht wählen           |
///
/// Für die Nachricht unter dem Mauszeiger:
///
/// | Kürzel  | Wirkung       |
/// |---------|---------------|
/// | ⌘R      | antworten     |
/// | ⇧⌘C     | kopieren      |
/// | ⇧⌘F     | weiterleiten  |
/// | ⌥⌘⌫     | löschen       |
///
/// In der Mehrfachauswahl (message_selection_bar.dart): ⌘C kopieren,
/// ⌫ oder ⌘⌫ löschen, ⇧⌘F weiterleiten, Esc fertig.
enum ChatShortcut {
  deleteChat,
  toggleRead,
  archive,
  mute,
  replyOlder,
  replyNewer,
  replyToHovered,
  copyHovered,
  forwardHovered,
  deleteHovered,
}

/// Ob ⌘ (Meta) die Kürzel trägt: macOS und iOS (iPad mit Tastatur).
bool get usesCommandKey =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Ein Kürzel mit ⌘ am Mac und iPad, sonst mit Strg.
SingleActivator primaryActivator(
  LogicalKeyboardKey key, {
  bool shift = false,
}) => SingleActivator(
  key,
  meta: usesCommandKey,
  control: !usesCommandKey,
  shift: shift,
);

/// Das Kürzel zu [key] mit den gedrückten Sondertasten, oder null.
///
/// [primary] ist ⌘ (Mac, iPad) bzw. Strg, [control] ⌃ (sonst Alt),
/// [option] ⌥ (nur Mac, iPad). [inputEmpty]: das Eingabefeld ist leer;
/// [arrowsFree]: ⌘↑/⌘↓ bewegen gerade keinen Cursor im Eingabefeld;
/// [hovering]: der Mauszeiger steht über einer Nachricht.
ChatShortcut? chatShortcutOf(
  LogicalKeyboardKey key, {
  required bool primary,
  required bool shift,
  required bool control,
  required bool option,
  required bool inputEmpty,
  required bool arrowsFree,
  required bool hovering,
}) {
  if (!primary) return null;
  if (option) {
    return !shift && !control && hovering && key == LogicalKeyboardKey.backspace
        ? ChatShortcut.deleteHovered
        : null;
  }
  if (control) {
    return !shift && key == LogicalKeyboardKey.keyA
        ? ChatShortcut.archive
        : null;
  }
  if (shift) {
    return switch (key) {
      LogicalKeyboardKey.backspace => ChatShortcut.deleteChat,
      LogicalKeyboardKey.keyU => ChatShortcut.toggleRead,
      LogicalKeyboardKey.keyM => ChatShortcut.mute,
      LogicalKeyboardKey.keyC when hovering => ChatShortcut.copyHovered,
      LogicalKeyboardKey.keyF when hovering => ChatShortcut.forwardHovered,
      _ => null,
    };
  }
  return switch (key) {
    LogicalKeyboardKey.backspace when inputEmpty => ChatShortcut.deleteChat,
    LogicalKeyboardKey.keyR when hovering => ChatShortcut.replyToHovered,
    LogicalKeyboardKey.arrowUp when arrowsFree => ChatShortcut.replyOlder,
    LogicalKeyboardKey.arrowDown when arrowsFree => ChatShortcut.replyNewer,
    _ => null,
  };
}

/// [chatShortcutOf] mit dem Zustand der Tastatur.
ChatShortcut? chatShortcutOfEvent(
  KeyEvent event, {
  required bool inputEmpty,
  required bool arrowsFree,
  required bool hovering,
}) {
  if (event is! KeyDownEvent) return null;
  final keyboard = HardwareKeyboard.instance;
  final apple = usesCommandKey;
  if (!apple && keyboard.isMetaPressed) return null;
  return chatShortcutOf(
    event.logicalKey,
    primary: apple ? keyboard.isMetaPressed : keyboard.isControlPressed,
    shift: keyboard.isShiftPressed,
    control: apple ? keyboard.isControlPressed : keyboard.isAltPressed,
    option: apple && keyboard.isAltPressed,
    inputEmpty: inputEmpty,
    arrowsFree: arrowsFree,
    hovering: hovering,
  );
}

/// Das nächste Antwortziel für ⌘↑ ([older]) bzw. ⌘↓ in [candidates] (neueste
/// zuerst), ausgehend von [current]. Null heißt: keine Antwort mehr (⌘↓ an
/// der neuesten Nachricht) oder nichts zu wählen.
T? nextReplyTarget<T>(
  List<T> candidates,
  T? current, {
  required bool older,
  required bool Function(T a, T b) same,
}) {
  if (candidates.isEmpty) return null;
  final index = current == null
      ? -1
      : candidates.indexWhere((c) => same(c, current));
  if (index == -1) return older ? candidates.first : null;
  final next = older ? index + 1 : index - 1;
  if (next < 0) return null;
  if (next >= candidates.length) return candidates.last;
  return candidates[next];
}
