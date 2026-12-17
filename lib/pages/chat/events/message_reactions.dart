// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:collection/collection.dart' show IterableExtension;
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class MessageReactions extends StatefulWidget {
  final Event event;
  final Timeline timeline;

  const MessageReactions(this.event, this.timeline, {super.key});

  @override
  State<MessageReactions> createState() => _MessageReactionsState();
}

/// Messenger (Bewegung): eine Reaktion, die dazukommt, springt auf; eine, die
/// verschwindet, schrumpft weg, und die anderen rücken nach. Beim ersten
/// Bauen (auch beim Scrollen) steht alles sofort da.
class _MessageReactionsState extends State<MessageReactions> {
  /// Schlüssel, die schon zu sehen waren; nur andere springen auf.
  final Set<String> _seen = {};
  bool _built = false;

  /// Stand beim letzten Bauen, um Verschwundene zu erkennen.
  List<_ReactionEntry> _last = const [];

  /// Reaktionen, die gerade verschwinden, mit ihrer alten Stelle.
  final Map<String, (int, _ReactionEntry)> _leaving = {};

  void _gone(String key) {
    if (!mounted) return;
    setState(() {
      _leaving.remove(key);
      _seen.remove(key);
    });
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final allReactionEvents = event.aggregatedEvents(
      widget.timeline,
      RelationshipTypes.reaction,
    );
    final reactionMap = <String, _ReactionEntry>{};
    final client = Matrix.of(context).client;

    for (final e in allReactionEvents) {
      final key = e.content
          .tryGetMap<String, Object?>('m.relates_to')
          ?.tryGet<String>('key');
      if (key != null) {
        if (!reactionMap.containsKey(key)) {
          reactionMap[key] = _ReactionEntry(
            key: key,
            count: 0,
            reacted: false,
            reactors: [],
          );
        }
        reactionMap[key]!.count++;
        reactionMap[key]!.reactors!.add(e.senderFromMemoryOrFallback);
        reactionMap[key]!.reacted |= e.senderId == e.room.client.userID;
      }
    }

    final reactionList = reactionMap.values.toList();
    reactionList.sort((a, b) => b.count - a.count > 0 ? 1 : -1);

    // Was beim letzten Mal da war und jetzt fehlt, bleibt zum Wegschrumpfen.
    for (final (i, old) in _last.indexed) {
      if (!reactionMap.containsKey(old.key)) _leaving[old.key] = (i, old);
    }
    _leaving.removeWhere((key, _) => reactionMap.containsKey(key));
    final shown = [...reactionList];
    for (final (i, old) in _leaving.values) {
      shown.insert(i.clamp(0, shown.length), old);
    }

    final animateNew = _built;
    final seenBefore = {..._seen};
    _seen.addAll(reactionMap.keys);
    _built = true;
    _last = reactionList;

    final ownMessage = event.senderId == event.room.client.userID;
    return SelectionContainer.disabled(
      child: Wrap(
        spacing: 4.0,
        runSpacing: 4.0,
        alignment: ownMessage ? WrapAlignment.end : WrapAlignment.start,
        children: [
          for (final r in shown)
            _ReactionPop(
              key: ValueKey(r.key),
              visible: reactionMap.containsKey(r.key),
              animateIn: animateNew && !seenBefore.contains(r.key),
              onGone: () => _gone(r.key),
              child: _Reaction(
                reactionKey: r.key,
                count: r.count,
                reacted: r.reacted,
                onTap: () {
                  if (r.reacted) {
                    final evt = allReactionEvents.firstWhereOrNull(
                      (e) =>
                          e.senderId == e.room.client.userID &&
                          e.content.tryGetMap('m.relates_to')?['key'] == r.key,
                    );
                    if (evt != null) {
                      showFutureLoadingDialog(
                        context: context,
                        future: evt.status.isSent
                            ? evt.redactEvent
                            : evt.cancelSend,
                      );
                    }
                  } else {
                    event.room.sendReaction(event.eventId, r.key);
                  }
                },
                onLongPress: () async => await _AdaptableReactorsDialog(
                  client: client,
                  reactionEntry: r,
                ).show(context),
              ),
            ),
        ],
      ),
    );
  }
}

/// Messenger (Bewegung): eine Reaktion springt auf (Breite, Größe, Blenden)
/// und schrumpft genauso weg; dann meldet sie sich mit [onGone] ab.
class _ReactionPop extends StatefulWidget {
  final bool visible;
  final bool animateIn;
  final VoidCallback onGone;
  final Widget child;

  const _ReactionPop({
    required this.visible,
    required this.animateIn,
    required this.onGone,
    required this.child,
    super.key,
  });

  @override
  State<_ReactionPop> createState() => _ReactionPopState();
}

class _ReactionPopState extends State<_ReactionPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.animateIn || !widget.visible ? 0 : 1,
  )..addStatusListener(_onStatus);
  late final CurvedAnimation _animation = CurvedAnimation(
    parent: _controller,
    curve: Motion.curve,
  );
  late final Animation<double> _scale = Tween(
    begin: 0.6,
    end: 1.0,
  ).animate(_animation);

  void _onStatus(AnimationStatus status) {
    if (status.isDismissed && !widget.visible) widget.onGone();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = Motion.of(context, Motion.fast);
    _controller.reverseDuration = Motion.of(context, Motion.exit);
    if (widget.visible && _controller.isDismissed) {
      _controller.forward();
    } else if (!widget.visible && _controller.isDismissed) {
      // Schon weg, ohne je zu sehen gewesen zu sein: gleich abmelden.
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onGone());
    }
  }

  @override
  void didUpdateWidget(_ReactionPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !widget.visible,
    child: SizeTransition(
      sizeFactor: _animation,
      axis: Axis.horizontal,
      alignment: Alignment.center,
      child: FadeTransition(
        opacity: _animation,
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    ),
  );
}

class _Reaction extends StatelessWidget {
  final String reactionKey;
  final int count;
  final bool? reacted;
  final void Function()? onTap;
  final void Function()? onLongPress;

  const _Reaction({
    required this.reactionKey,
    required this.count,
    required this.reacted,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const textStyle = TextStyle(fontSize: 14);
    Widget content;
    if (reactionKey.startsWith('mxc://')) {
      content = MxcImage(
        uri: Uri.parse(reactionKey),
        width: 20,
        height: 20,
        animated: false,
        isThumbnail: false,
        cacheKey: 'react_emote_$reactionKey',
      );
    } else {
      var renderKey = Characters(reactionKey);
      if (renderKey.length > 10) {
        renderKey = renderKey.getRange(0, 9) + Characters('…');
      }
      content = Text(renderKey.toString(), style: textStyle);
    }
    final duration = Motion.of(context, Motion.fast);
    return InkWell(
      onTap: () => onTap != null ? onTap!() : null,
      onLongPress: () => onLongPress != null ? onLongPress!() : null,
      borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
      // Messenger (Bewegung): der Rand der eigenen Reaktion blendet über,
      // die Zahl wechselt mit Blenden und die Breite gleitet mit.
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.curve,
        decoration: BoxDecoration(
          color: theme.colorScheme.secondaryContainer,
          border: Border.all(
            color: reacted == true
                ? theme.colorScheme.secondary
                : theme.colorScheme.secondaryContainer,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
        ),
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: MotionSize(
          duration: Motion.fast,
          child: Row(
            mainAxisSize: .min,
            children: [
              content,
              MotionSwitcher(
                child: count > 1
                    ? Padding(
                        key: ValueKey(count),
                        padding: const EdgeInsetsDirectional.only(start: 2),
                        child: Text(count.toString(), style: textStyle),
                      )
                    : const SizedBox.shrink(key: ValueKey(1)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionEntry {
  String key;
  int count;
  bool reacted;
  List<User>? reactors;

  _ReactionEntry({
    required this.key,
    required this.count,
    required this.reacted,
    this.reactors,
  });
}

class _AdaptableReactorsDialog extends StatelessWidget {
  final Client? client;
  final _ReactionEntry? reactionEntry;

  const _AdaptableReactorsDialog({this.client, this.reactionEntry});

  // Messenger (Dialog-Stil): über den gemeinsamen Dialog-Helfer.
  Future<bool?> show(BuildContext context) => showAppDialog(
    context: context,
    builder: (context) => this,
    barrierDismissible: true,
    useRootNavigator: false,
  );

  @override
  Widget build(BuildContext context) {
    final body = Wrap(
      spacing: 8.0,
      runSpacing: 4.0,
      alignment: WrapAlignment.center,
      children: <Widget>[
        for (final reactor in reactionEntry!.reactors!)
          Chip(
            avatar: Avatar(
              mxContent: reactor.avatarUrl,
              name: reactor.displayName,
              client: client,
              presenceUserId: reactor.stateKey,
            ),
            label: Text(reactor.calcCleanDisplayname()),
          ),
      ],
    );

    final title = Center(child: Text(reactionEntry!.key));

    // Messenger (Dialog-Stil): die gemeinsame Dialog-Karte.
    return AppDialog(title: title, content: body, scrollable: true);
  }
}
