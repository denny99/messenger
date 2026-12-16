import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/resize_video.dart';
import 'package:fluffychat/utils/size_string.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// The files waiting above the input until the next send: images and videos
/// as thumbnails, other files as a chip with name and size, each with an ×.
class AttachmentTray extends StatelessWidget {
  final List<XFile> files;
  final ValueChanged<XFile> onRemove;

  static const double tileSize = 72;

  const AttachmentTray({
    required this.files,
    required this.onRemove,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: tileSize + 16,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        itemCount: files.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final file = files[i];
          return _AttachmentTile(
            key: ObjectKey(file),
            file: file,
            onRemove: () => onRemove(file),
          );
        },
      ),
    );
  }
}

class _AttachmentTile extends StatefulWidget {
  final XFile file;
  final VoidCallback onRemove;

  const _AttachmentTile({
    required this.file,
    required this.onRemove,
    super.key,
  });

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
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                final fallback = Icon(
                  _kind == AttachmentKind.video
                      ? Icons.movie_outlined
                      : Icons.image_outlined,
                  color: theme.colorScheme.onSurfaceVariant,
                );
                if (bytes == null) {
                  return Center(
                    child: snapshot.connectionState == ConnectionState.done
                        ? fallback
                        : const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                            ),
                          ),
                  );
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      cacheWidth:
                          (AttachmentTray.tileSize *
                                  MediaQuery.devicePixelRatioOf(context))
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
              },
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
                    builder: (context, snapshot) => Text(
                      snapshot.data?.sizeString ?? '',
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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
