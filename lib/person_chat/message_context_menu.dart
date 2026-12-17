import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/emoji_picker_dialog.dart';
import 'package:fluffychat/pages/chat/event_info_dialog.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/copy_media.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/event_extension.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'chat_shortcuts.dart';
import 'chat_shortcuts_view.dart';
import 'message_actions.dart';

// Messenger (Nachrichten-Menü): Umgang mit einer Nachricht wie in WhatsApp,
// Signal und Telegram statt FluffyChats Auswahl. Tippen tut nichts; am Desktop
// zeigt Überfahren mit der Maus zwei Knöpfe neben der Blase
// ([MessageHoverActions]), Rechtsklick öffnet das Menü am Zeiger; am Handy
// öffnet langes Drücken das Menü als Ebene über dem abgedunkelten Verlauf mit
// der angehobenen Blase. Mehrfachauswahl nur über „Auswählen“.

/// Schnell-Reaktionen oben im Menü; „+“ öffnet die volle Auswahl.
const messageQuickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Wo das Menü einer Nachricht aufgeht.
class MessageMenuAnchor {
  /// Zeiger bzw. Finger (global).
  final Offset position;

  /// Rechteck der Blase (global); am Handy steht die angehobene Blase hier.
  final Rect? bubbleRect;

  /// Bild der Blase für die angehobene Ansicht (nur Touch).
  final ui.Image? preview;

  /// Langes Drücken am Touchscreen: Ebene mit Blase statt Kontextmenü.
  final bool touch;

  /// Eigene Nachricht: Menü und Blase rechtsbündig.
  final bool ownMessage;

  const MessageMenuAnchor({
    required this.position,
    this.bubbleRect,
    this.preview,
    this.touch = false,
    this.ownMessage = false,
  });

  /// Anker an der Blase in [bubbleContext] (dessen RenderBox ist die Blase);
  /// bei [touch] mit einem Bild der Blase aus der ersten RepaintBoundary
  /// darunter.
  factory MessageMenuAnchor.ofBubble(
    BuildContext bubbleContext,
    Offset position, {
    required bool touch,
    required bool ownMessage,
  }) {
    final box = bubbleContext.findRenderObject();
    Rect? rect;
    ui.Image? preview;
    if (box is RenderBox && box.hasSize) {
      rect = box.localToGlobal(Offset.zero) & box.size;
      if (touch) {
        final boundary = _findBoundary(box);
        try {
          preview = boundary?.toImageSync(
            pixelRatio: MediaQuery.devicePixelRatioOf(bubbleContext),
          );
        } catch (_) {
          // Ohne Bild bleibt nur die Blase im Verlauf; das Menü geht trotzdem.
        }
      }
    }
    return MessageMenuAnchor(
      position: position,
      bubbleRect: rect,
      preview: preview,
      touch: touch,
      ownMessage: ownMessage,
    );
  }

  static RenderRepaintBoundary? _findBoundary(RenderObject object) {
    if (object is RenderRepaintBoundary) return object;
    RenderRepaintBoundary? found;
    object.visitChildren((child) => found ??= _findBoundary(child));
    return found;
  }
}

/// Ein Eintrag im Menü.
class MessageMenuEntry {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  /// Messenger (Kürzel): das Tastenkürzel für die Nachricht unter der Maus,
  /// rechts im Menü am Zeiger (am Handy nie).
  final String? shortcut;

  const MessageMenuEntry(
    this.icon,
    this.label,
    this.onTap, {
    this.destructive = false,
    this.shortcut,
  });
}

/// Die Einträge für [event] in der Reihenfolge des Menüs; was nicht geht,
/// fehlt ([SelectionActions]).
List<MessageMenuEntry> messageMenuEntries({
  required L10n l10n,
  required Event event,
  required SelectionActions actions,
  required VoidCallback onReply,
  VoidCallback? onReplyInThread,
  required VoidCallback onCopy,
  required VoidCallback onCopyMedia,

  /// Medium ohne Beschriftung: „Bild kopieren“ ersetzt „Kopieren“.
  bool mediaOnly = false,
  required VoidCallback onForward,
  required VoidCallback onClaude,
  required VoidCallback onEdit,
  required VoidCallback onPin,
  required VoidCallback onSave,
  required VoidCallback onInfo,
  required VoidCallback onSelect,
  required VoidCallback onReport,
  required VoidCallback onDelete,
  required VoidCallback onSendAgain,
  MessageMenuEntry? sendElsewhere,
  MessageMenuEntry? playEffect,
}) => [
  if (actions.sendAgain)
    MessageMenuEntry(
      Icons.send_outlined,
      l10n.messageMenuSendAgain,
      onSendAgain,
    ),
  if (actions.reply)
    MessageMenuEntry(
      Icons.reply,
      l10n.reply,
      onReply,
      shortcut: shortcutLabelOf(l10n, ChatShortcut.replyToHovered),
    ),
  if (actions.reply &&
      onReplyInThread != null &&
      event.relationshipType != RelationshipTypes.thread)
    MessageMenuEntry(Icons.forum_outlined, l10n.replyInThread, onReplyInThread),
  if (actions.copy && !(actions.copyMedia && mediaOnly))
    MessageMenuEntry(
      Icons.copy_outlined,
      l10n.copy,
      onCopy,
      shortcut: shortcutLabelOf(l10n, ChatShortcut.copyHovered),
    ),
  if (actions.copyMedia)
    MessageMenuEntry(
      Icons.file_copy_outlined,
      copyMediaLabel(l10n, event.messageType),
      onCopyMedia,
      shortcut: mediaOnly
          ? shortcutLabelOf(l10n, ChatShortcut.copyHovered)
          : null,
    ),
  if (actions.forward)
    MessageMenuEntry(
      Icons.forward_outlined,
      l10n.forward,
      onForward,
      shortcut: shortcutLabelOf(l10n, ChatShortcut.forwardHovered),
    ),
  // Messenger: eigene Nachricht über einen anderen Kanal der Person.
  ?sendElsewhere,
  // Messenger (Effekte): Konfetti & Co. noch einmal.
  ?playEffect,
  if (!event.redacted)
    MessageMenuEntry(
      Icons.auto_awesome_outlined,
      l10n.messageMenuToClaude,
      onClaude,
    ),
  if (actions.edit) MessageMenuEntry(Icons.edit_outlined, l10n.edit, onEdit),
  if (actions.pin)
    actions.pinned
        ? MessageMenuEntry(Icons.push_pin, l10n.messageMenuUnpin, onPin)
        : MessageMenuEntry(Icons.push_pin_outlined, l10n.messageMenuPin, onPin),
  if (actions.save)
    MessageMenuEntry(Icons.download_outlined, l10n.save, onSave),
  if (actions.info)
    MessageMenuEntry(Icons.info_outline, l10n.messageMenuInfo, onInfo),
  if (!event.redacted)
    MessageMenuEntry(Icons.check_circle_outline, l10n.select, onSelect),
  if (actions.report && event.senderId != event.room.client.userID)
    MessageMenuEntry(Icons.flag_outlined, l10n.messageMenuReport, onReport),
  if (actions.delete)
    MessageMenuEntry(
      Icons.delete_outline,
      l10n.delete,
      onDelete,
      destructive: true,
      shortcut: shortcutLabelOf(l10n, ChatShortcut.deleteHovered),
    ),
];

/// Die eigenen Reaktionen auf [event]: Schlüssel → Reaktions-Event (zum
/// Zurücknehmen).
Map<String, Event> ownReactions(Event event, Timeline? timeline) {
  if (timeline == null) return const {};
  final me = event.room.client.userID;
  return {
    for (final r in event.aggregatedEvents(
      timeline,
      RelationshipTypes.reaction,
    ))
      if (r.senderId == me && r.type == EventTypes.Reaction)
        ?r.content
                .tryGetMap<String, Object?>('m.relates_to')
                ?.tryGet<String>('key'):
            r,
  };
}

/// Öffnet das Menü für [event] und erledigt die gewählte Aktion. Was das
/// Eingabefeld oder den Verlauf der Seite ändert (Antworten, Thread,
/// Bearbeiten, Auswählen), geht über die Rückrufe an die Seite.
Future<void> openMessageMenu(
  BuildContext context, {
  required Event event,
  required MessageMenuAnchor anchor,
  required String? myUserId,
  required Timeline? Function(String roomId) timelineOf,
  required void Function(Event event) onReply,
  void Function(Event event)? onReplyInThread,
  required void Function(Event event) onEdit,
  required void Function(Event event) onSelect,
  VoidCallback? onSendElsewhere,
  VoidCallback? onPlayEffect,
  bool reactionsOnly = false,
}) {
  final actions = SelectionActions.of([event], myUserId: myUserId);
  final timeline = timelineOf(event.room.id);
  final reacted = ownReactions(event, timeline);
  final canReact =
      event.room.canSendDefaultMessages &&
      event.status.isSynced &&
      !event.redacted;

  Future<void> react(String emoji) async {
    final existing = reacted[emoji];
    if (existing != null) {
      await existing.redactEvent();
    } else {
      await event.room.sendReaction(event.eventId, emoji);
    }
  }

  final entries = reactionsOnly
      ? const <MessageMenuEntry>[]
      : messageMenuEntries(
          l10n: L10n.of(context),
          event: event,
          actions: actions,
          onReply: () => onReply(event),
          onReplyInThread: onReplyInThread == null
              ? null
              : () => onReplyInThread(event),
          onCopy: () => copyMessages(context, [event], timelineOf),
          onCopyMedia: () => event.copyMedia(context),
          mediaOnly: copiesMediaOnly(event, timeline),
          onForward: () => forwardMessages(context, [event], timelineOf),
          onClaude: () => sendToClaude(context, event, timeline),
          onEdit: () => onEdit(event),
          onPin: () => togglePinMessage(context, event),
          onSave: () => event.saveFile(context),
          onInfo: () => event.showInfoDialog(context),
          onSelect: () => onSelect(event),
          onReport: () => reportMessage(context, event),
          onDelete: () => deleteMessages(context, [event]),
          onSendAgain: () => sendMessageAgain(event, timeline),
          sendElsewhere: onSendElsewhere == null
              ? null
              : MessageMenuEntry(
                  Icons.alt_route_outlined,
                  L10n.of(context).sendViaOtherChannel,
                  onSendElsewhere,
                ),
          playEffect: onPlayEffect == null
              ? null
              : MessageMenuEntry(
                  Icons.celebration_outlined,
                  L10n.of(context).messageMenuPlayEffect,
                  onPlayEffect,
                ),
        );

  return showMessageContextMenu(
    context,
    anchor: anchor,
    entries: entries,
    reacted: canReact ? reacted.keys.toSet() : const {},
    onReact: canReact ? react : null,
    onMoreReactions: canReact
        ? () async {
            final emoji = await pickReactionEmoji(context);
            if (emoji != null) await react(emoji);
          }
        : null,
  );
}

/// Volle Emoji-Auswahl für eine Reaktion.
Future<String?> pickReactionEmoji(BuildContext context) {
  return showAdaptiveBottomSheet<String>(
    context: context,
    builder: (context) => Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context).messageMenuReact),
        leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
      ),
      // Messenger: upstream-PR #3450 (Suche), füllt das Blatt ganz.
      body: EmojiPickerDialog(
        onEmojiSelected: (_, emoji) => Navigator.of(context).pop(emoji.emoji),
        backgroundColor: Colors.transparent,
        initCategory: Category.SMILEYS,
      ),
    ),
  );
}

/// Zeigt das Menü: am Desktop als Kontextmenü am Zeiger (Reaktionen oben,
/// darunter die Einträge), am Touchscreen als Ebene über dem abgedunkelten,
/// unscharfen Verlauf mit Reaktionen über und Einträgen unter der
/// angehobenen Blase. Ein Eintrag schließt das Menü und läuft danach.
Future<void> showMessageContextMenu(
  BuildContext context, {
  required MessageMenuAnchor anchor,
  required List<MessageMenuEntry> entries,
  Set<String> reacted = const {},
  Future<void> Function(String emoji)? onReact,
  VoidCallback? onMoreReactions,
}) async {
  if (anchor.touch) HapticFeedback.mediumImpact();
  final action = await showGeneralDialog<VoidCallback>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: L10n.of(context).messageMenuClose,
    barrierColor: Colors.transparent,
    // Messenger (Bewegung): bei „Bewegung reduzieren“ sofort da.
    transitionDuration: Motion.of(context, Motion.fast),
    pageBuilder: (context, _, _) => _MessageMenuLayer(
      anchor: anchor,
      entries: entries,
      reacted: reacted,
      onReact: onReact == null
          ? null
          : (emoji) =>
                () => onReact(emoji),
      onMoreReactions: onMoreReactions,
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
    ),
  );
  action?.call();
}

enum _Slot { reactions, preview, menu }

class _MessageMenuLayer extends StatelessWidget {
  final MessageMenuAnchor anchor;
  final List<MessageMenuEntry> entries;
  final Set<String> reacted;
  final VoidCallback Function(String emoji)? onReact;
  final VoidCallback? onMoreReactions;

  const _MessageMenuLayer({
    required this.anchor,
    required this.entries,
    required this.reacted,
    required this.onReact,
    required this.onMoreReactions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final touch = anchor.touch;
    final reactions = onReact == null
        ? null
        : _ReactionRow(
            reacted: reacted,
            onReact: (emoji) => Navigator.of(context).pop(onReact!(emoji)),
            onMore: onMoreReactions == null
                ? null
                : () => Navigator.of(context).pop(onMoreReactions),
            touch: touch,
          );
    final list = entries.isEmpty
        ? null
        : _EntryList(entries: entries, touch: touch);
    final preview = anchor.preview;
    final rect = anchor.bubbleRect;

    final Widget content;
    if (touch) {
      content = CustomMultiChildLayout(
        delegate: _TouchLayout(
          anchor: anchor,
          padding: MediaQuery.paddingOf(context),
        ),
        children: [
          if (reactions != null)
            LayoutId(id: _Slot.reactions, child: _card(theme, reactions)),
          if (preview != null && rect != null)
            LayoutId(
              id: _Slot.preview,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(60),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: rect.height,
                      child: RawImage(
                        image: preview,
                        width: rect.width,
                        height: rect.height,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (list != null)
            LayoutId(
              id: _Slot.menu,
              child: _card(theme, SingleChildScrollView(child: list)),
            ),
        ],
      );
    } else {
      content = CustomSingleChildLayout(
        delegate: _PointerLayout(anchor.position),
        child: _card(
          theme,
          IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?reactions,
                if (reactions != null && list != null) const Divider(height: 1),
                if (list != null)
                  Flexible(child: SingleChildScrollView(child: list)),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            onSecondaryTap: () => Navigator.of(context).pop(),
            child: touch
                ? BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: ColoredBox(color: Colors.black.withAlpha(70)),
                  )
                : const SizedBox.expand(),
          ),
        ),
        Positioned.fill(child: content),
      ],
    );
  }

  Widget _card(ThemeData theme, Widget child) => Material(
    elevation: 8,
    color: theme.colorScheme.surfaceContainer,
    shadowColor: Colors.black54,
    borderRadius: BorderRadius.circular(anchor.touch ? 16 : 10),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _ReactionRow extends StatelessWidget {
  final Set<String> reacted;
  final void Function(String emoji) onReact;
  final VoidCallback? onMore;
  final bool touch;

  const _ReactionRow({
    required this.reacted,
    required this.onReact,
    required this.onMore,
    required this.touch,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = touch ? 44.0 : 36.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final emoji in messageQuickReactions)
            // Messenger (Bewegung): das Emoji gibt beim Drücken nach.
            PressScale(
              hoverScale: 1.12,
              pressedScale: 0.9,
              child: SizedBox.square(
                dimension: size,
                child: InkResponse(
                  radius: size / 2,
                  onTap: () => onReact(emoji),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: reacted.contains(emoji)
                        ? BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.primaryContainer,
                          )
                        : null,
                    child: Text(
                      emoji,
                      style: TextStyle(fontSize: touch ? 26 : 22),
                    ),
                  ),
                ),
              ),
            ),
          if (onMore != null)
            SizedBox.square(
              dimension: size,
              child: IconButton(
                padding: EdgeInsets.zero,
                tooltip: L10n.of(context).messageMenuMoreReactions,
                icon: const Icon(Icons.add),
                onPressed: onMore,
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryList extends StatelessWidget {
  final List<MessageMenuEntry> entries;
  final bool touch;

  const _EntryList({required this.entries, required this.touch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in entries)
            InkWell(
              onTap: () => Navigator.of(context).pop(entry.onTap),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: touch ? 12 : 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      entry.icon,
                      size: 20,
                      color: entry.destructive
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 14),
                    Text(
                      entry.label,
                      style: TextStyle(
                        color: entry.destructive
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    // Messenger (Kürzel): rechtsbündig, nur am Zeiger.
                    if (entry.shortcut case final shortcut? when !touch) ...[
                      const Spacer(),
                      ShortcutLabel(shortcut),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kontextmenü am Zeiger, wie PopupMenu innerhalb des Bildschirms gehalten.
class _PointerLayout extends SingleChildLayoutDelegate {
  final Offset position;
  _PointerLayout(this.position);

  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        constraints.biggest,
      ).deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = position.dx;
    var y = position.dy;
    if (x + child.width > size.width - _margin) x -= child.width;
    if (y + child.height > size.height - _margin) y -= child.height;
    return Offset(
      x.clamp(_margin, math.max(_margin, size.width - child.width - _margin)),
      y.clamp(_margin, math.max(_margin, size.height - child.height - _margin)),
    );
  }

  @override
  bool shouldRelayout(_PointerLayout old) => old.position != position;
}

/// Am Touchscreen: Reaktionen über, Einträge unter der angehobenen Blase,
/// zusammen so verschoben, dass alles auf den Bildschirm passt; eine sehr
/// hohe Blase wird oben angeschnitten gezeigt.
class _TouchLayout extends MultiChildLayoutDelegate {
  final MessageMenuAnchor anchor;
  final EdgeInsets padding;
  _TouchLayout({required this.anchor, required this.padding});

  static const _gap = 8.0;
  static const _margin = 12.0;

  @override
  void performLayout(Size size) {
    final top = padding.top + _margin;
    final bottom = size.height - padding.bottom - _margin;
    final width = size.width - 2 * _margin;
    final loose = BoxConstraints(maxWidth: width, maxHeight: bottom - top);

    final reactions = hasChild(_Slot.reactions)
        ? layoutChild(_Slot.reactions, loose)
        : Size.zero;
    final menuMax = math.max(0.0, (bottom - top) * 0.55);
    final menu = hasChild(_Slot.menu)
        ? layoutChild(
            _Slot.menu,
            BoxConstraints(maxWidth: math.min(width, 280), maxHeight: menuMax),
          )
        : Size.zero;
    final rect =
        anchor.bubbleRect ??
        Rect.fromCenter(center: anchor.position, width: 0, height: 0);
    final previewMax = math.max(
      0.0,
      bottom - top - reactions.height - menu.height - 2 * _gap,
    );
    final preview = hasChild(_Slot.preview)
        ? layoutChild(
            _Slot.preview,
            BoxConstraints.tightFor(
              width: rect.width,
              height: math.min(rect.height, previewMax),
            ),
          )
        : Size(rect.width, 0);

    final total =
        reactions.height +
        (reactions.height > 0 ? _gap : 0) +
        preview.height +
        (menu.height > 0 ? _gap : 0) +
        menu.height;
    var y = rect.top - reactions.height - (reactions.height > 0 ? _gap : 0);
    y = math.max(top, math.min(y, bottom - total));

    double alignX(double w) {
      final x = anchor.ownMessage ? rect.right - w : rect.left;
      return x.clamp(_margin, math.max(_margin, size.width - w - _margin));
    }

    if (hasChild(_Slot.reactions)) {
      positionChild(_Slot.reactions, Offset(alignX(reactions.width), y));
      y += reactions.height + _gap;
    }
    if (hasChild(_Slot.preview)) {
      positionChild(_Slot.preview, Offset(rect.left, y));
    }
    y += preview.height + _gap;
    if (hasChild(_Slot.menu)) {
      positionChild(_Slot.menu, Offset(alignX(menu.width), y));
    }
  }

  @override
  bool shouldRelayout(_TouchLayout old) =>
      old.anchor != anchor || old.padding != padding;
}

/// Am Desktop: beim Überfahren der Nachrichtenzeile zwei kleine Knöpfe neben
/// der Blase (Reagieren, Mehr). Ihr Platz ist immer reserviert, sie blenden
/// nur ein; so bewegt sich nichts. Ohne [enabled] nur [child].
class MessageHoverActions extends StatefulWidget {
  final bool enabled;
  final bool ownMessage;
  final void Function(Offset position) onReact;
  final void Function(Offset position) onMore;
  final Widget child;

  const MessageHoverActions({
    required this.enabled,
    required this.ownMessage,
    required this.onReact,
    required this.onMore,
    required this.child,
    super.key,
  });

  @override
  State<MessageHoverActions> createState() => _MessageHoverActionsState();
}

class _MessageHoverActionsState extends State<MessageHoverActions> {
  bool _hovered = false;

  Offset _below(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Offset.zero;
    return box.localToGlobal(box.size.bottomLeft(Offset.zero));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final theme = Theme.of(context);
    Widget button(IconData icon, String tooltip, void Function(Offset) on) =>
        Builder(
          builder: (context) => SizedBox.square(
            dimension: 28,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: tooltip,
              color: theme.colorScheme.onSurfaceVariant,
              icon: Icon(icon),
              onPressed: () => on(_below(context)),
            ),
          ),
        );
    final buttons = IgnorePointer(
      ignoring: !_hovered,
      child: AnimatedOpacity(
        opacity: _hovered ? 1 : 0,
        duration: Motion.of(context, const Duration(milliseconds: 100)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                button(
                  Icons.add_reaction_outlined,
                  L10n.of(context).messageMenuReact,
                  widget.onReact,
                ),
                button(Icons.expand_more, L10n.of(context).more, widget.onMore),
              ],
            ),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisAlignment: widget.ownMessage
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: widget.ownMessage
            ? [buttons, Flexible(child: widget.child)]
            : [Flexible(child: widget.child), buttons],
      ),
    );
  }
}
