import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/resize_video.dart';
import 'package:fluffychat/utils/size_string.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// The files waiting above the input until the next send: images and videos
/// as thumbnails, other files as a chip with name and size, each with an ×.
///
/// Messenger (Bewegung): eine Datei, die dazukommt, wächst herein, eine
/// entfernte schrumpft weg und die anderen rücken nach. Die Dateien beim
/// ersten Bauen stehen sofort da.
class AttachmentTray extends StatefulWidget {
  final List<XFile> files;
  final ValueChanged<XFile> onRemove;

  static const double tileSize = 72;

  const AttachmentTray({
    required this.files,
    required this.onRemove,
    super.key,
  });

  @override
  State<AttachmentTray> createState() => _AttachmentTrayState();
}

class _AttachmentTrayState extends State<AttachmentTray> {
  /// Was zu sehen ist: die Dateien und die, die gerade gehen.
  late List<XFile> _shown = [...widget.files];

  /// Dateien, die gerade wegschrumpfen.
  final Set<XFile> _leaving = Set.identity();

  /// Dateien, die nach dem ersten Bauen dazukamen und hereinwachsen.
  final Set<XFile> _entering = Set.identity();

  @override
  void didUpdateWidget(AttachmentTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = Set<XFile>.identity()..addAll(widget.files);
    final before = Set<XFile>.identity()..addAll(_shown);
    for (final file in widget.files) {
      if (!before.contains(file)) _entering.add(file);
    }
    _leaving
      ..removeWhere(current.contains)
      ..addAll(_shown.where((file) => !current.contains(file)));
    // Die Gehenden bleiben an ihrer alten Stelle stehen.
    final shown = [...widget.files];
    for (final (i, file) in _shown.indexed) {
      if (_leaving.contains(file)) shown.insert(i.clamp(0, shown.length), file);
    }
    _shown = shown;
  }

  void _gone(XFile file) {
    if (!mounted || !_leaving.contains(file)) return;
    setState(() {
      _leaving.remove(file);
      _entering.remove(file);
      _shown.remove(file);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AttachmentTray.tileSize + 16,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        // Der Abstand hängt rechts an jeder Kachel, damit er mitschrumpft.
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        itemCount: _shown.length,
        itemBuilder: (context, i) {
          final file = _shown[i];
          return _TrayEntry(
            key: ObjectKey(file),
            visible: !_leaving.contains(file),
            animateIn: _entering.contains(file),
            onGone: () => _gone(file),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _AttachmentTile(
                file: file,
                onRemove: () => widget.onRemove(file),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Wächst waagerecht herein (Breite, Blenden, leichtes Skalieren) und
/// schrumpft genauso weg; danach meldet sie sich mit [onGone] ab.
class _TrayEntry extends StatefulWidget {
  final bool visible;
  final bool animateIn;
  final VoidCallback onGone;
  final Widget child;

  const _TrayEntry({
    required this.visible,
    required this.animateIn,
    required this.onGone,
    required this.child,
    super.key,
  });

  @override
  State<_TrayEntry> createState() => _TrayEntryState();
}

class _TrayEntryState extends State<_TrayEntry>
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
    begin: Motion.panelScale,
    end: 1.0,
  ).animate(_animation);

  void _onStatus(AnimationStatus status) {
    if (status.isDismissed && !widget.visible) widget.onGone();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = Motion.of(context, Motion.medium);
    _controller.reverseDuration = Motion.of(context, Motion.exit);
    if (widget.visible && _controller.isDismissed) {
      _controller.forward();
    } else if (!widget.visible && _controller.isDismissed) {
      // Schon weg, ohne je zu sehen gewesen zu sein: gleich abmelden.
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onGone());
    }
  }

  @override
  void didUpdateWidget(_TrayEntry oldWidget) {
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
      alignment: Alignment.centerLeft,
      child: FadeTransition(
        opacity: _animation,
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    ),
  );
}

class _AttachmentTile extends StatefulWidget {
  final XFile file;
  final VoidCallback onRemove;

  const _AttachmentTile({required this.file, required this.onRemove});

  @override
  State<_AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<_AttachmentTile> {
  late final AttachmentKind _kind = attachmentKindOf(widget.file);

  /// Preview bytes: the image itself, or a video's thumbnail (mobile only).
  late final Future<Uint8List?> _preview = _loadPreview();

  late final Future<int> _length = widget.file.length();

  Future<Uint8List?> _loadPreview() async {
    try {
      switch (_kind) {
        case AttachmentKind.image:
          return await widget.file.readAsBytes();
        case AttachmentKind.video:
          if (!PlatformInfos.isMobile) return null;
          return (await widget.file.getVideoThumbnail())?.bytes;
        case AttachmentKind.audio:
        case AttachmentKind.file:
          return null;
      }
    } catch (e, s) {
      Logs().w('Unable to preview attachment', e, s);
      return null;
    }
  }

  /// Kreisel, Ersatzsymbol oder Vorschau, je mit eigenem Key fürs Überblenden.
  Widget _previewFor(BuildContext context, AsyncSnapshot<Uint8List?> snapshot) {
    final theme = Theme.of(context);
    final bytes = snapshot.data;
    final fallback = Icon(
      _kind == AttachmentKind.video
          ? Icons.movie_outlined
          : Icons.image_outlined,
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (bytes == null) {
      final done = snapshot.connectionState == ConnectionState.done;
      return Center(
        key: ValueKey(done ? 'fallback' : 'loading'),
        child: done
            ? fallback
            : const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator.adaptive(strokeWidth: 2),
              ),
      );
    }
    return Stack(
      key: const ValueKey('preview'),
      fit: StackFit.expand,
      children: [
        Image.memory(
          bytes,
          fit: BoxFit.cover,
          cacheWidth:
              (AttachmentTray.tileSize * MediaQuery.devicePixelRatioOf(context))
                  .round(),
          errorBuilder: (_, _, _) => Center(child: fallback),
        ),
        if (_kind == AttachmentKind.video)
          Center(
            child: Icon(
              Icons.play_circle_outline,
              color: theme.appColors.onMedia,
              size: 28,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(12);
    final isMedia =
        _kind == AttachmentKind.image || _kind == AttachmentKind.video;

    final Widget content;
    if (isMedia) {
      content = ClipRRect(
        borderRadius: radius,
        child: SizedBox.square(
          dimension: AttachmentTray.tileSize,
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: FutureBuilder<Uint8List?>(
              future: _preview,
              // Messenger (Bewegung): Kreisel und Vorschau blenden über.
              builder: (context, snapshot) => MotionSwitcher(
                scale: 1,
                child: _previewFor(context, snapshot),
              ),
            ),
          ),
        ),
      );
    } else {
      content = Container(
        height: AttachmentTray.tileSize,
        constraints: const BoxConstraints(minWidth: 120, maxWidth: 220),
        padding: const EdgeInsets.fromLTRB(10, 8, 30, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: radius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _kind == AttachmentKind.audio
                  ? Icons.audio_file_outlined
                  : Icons.description_outlined,
              size: 28,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  FutureBuilder<int>(
                    future: _length,
                    // Messenger (Bewegung): die Größe blendet auf.
                    builder: (context, snapshot) => AnimatedOpacity(
                      opacity: snapshot.hasData ? 1 : 0,
                      duration: Motion.of(context, Motion.fast),
                      curve: Motion.curve,
                      child: Text(
                        snapshot.data?.sizeString ?? '',
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Stack(
      children: [
        Tooltip(message: widget.file.name, child: content),
        Positioned(
          top: 4,
          right: 4,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            clipBehavior: Clip.hardEdge,
            child: IconButton(
              tooltip: L10n.of(context).remove,
              onPressed: widget.onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 22, height: 22),
              iconSize: 14,
              color: theme.appColors.onMedia,
              icon: const Icon(Icons.close),
            ),
          ),
        ),
      ],
    );
  }
}
