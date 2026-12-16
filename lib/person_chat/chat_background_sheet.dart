import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/file_selector.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'chat_background.dart';

/// Messenger (Hintergrund je Chat): Auswahl „Hintergrund für diesen Chat“
/// aus dem Menü des Chats. Jede Wahl gilt sofort, der Verlauf dahinter blendet
/// über; das Blatt bleibt offen, damit man vergleichen kann.
Future<void> showChatBackgroundSheet(
  BuildContext context, {
  required Client client,
  required List<String> chatIds,
}) => showAdaptiveBottomSheet(
  context: context,
  builder: (_) => ChatBackgroundChooser(client: client, chatIds: chatIds),
);

class ChatBackgroundChooser extends StatefulWidget {
  final Client client;
  final List<String> chatIds;

  const ChatBackgroundChooser({
    required this.client,
    required this.chatIds,
    super.key,
  });

  @override
  State<ChatBackgroundChooser> createState() => _ChatBackgroundChooserState();
}

class _ChatBackgroundChooserState extends State<ChatBackgroundChooser> {
  @override
  void initState() {
    super.initState();
    ChatBackgrounds.changes.addListener(_refresh);
  }

  @override
  void dispose() {
    ChatBackgrounds.changes.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _choose(ChatBackground? background) => showFutureLoadingDialog(
    context: context,
    future: () =>
        ChatBackgrounds.set(widget.client, widget.chatIds, background),
  );

  Future<void> _pickImage() async {
    final picked = await selectFiles(context, type: FileType.image);
    final file = picked.firstOrNull;
    if (file == null || !mounted) return;
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        final url = await widget.client.uploadContent(
          await file.readAsBytes(),
          filename: file.name,
        );
        await ChatBackgrounds.set(
          widget.client,
          widget.chatIds,
          ChatBackground.image(url),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final current = ChatBackgrounds.of(widget.client, widget.chatIds);
    final image = current?.kind == ChatBackgroundKind.image
        ? current!.image
        : null;
    final now = seasonFor(DateTime.now());

    Widget icon(IconData icon) => ColoredBox(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Center(
        child: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
      ),
    );
    Widget season(Season season) => ColoredBox(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Image.asset(
          'assets/logo/seasons/png/${season.name}.png',
          fit: BoxFit.contain,
        ),
      ),
    );
    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Text(
                      l10n.chatBackground,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                CloseButton(onPressed: () => Navigator.of(context).pop()),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _BackgroundTile(
                  label: l10n.chatBackgroundDefault,
                  selected: current == null,
                  onTap: () => _choose(null),
                  preview: icon(Icons.wallpaper_outlined),
                ),
                _BackgroundTile(
                  label: l10n.chatBackgroundNone,
                  selected: current?.kind == ChatBackgroundKind.none,
                  onTap: () => _choose(const ChatBackground.none()),
                  preview: icon(Icons.format_color_reset_outlined),
                ),
                _BackgroundTile(
                  label: l10n.chatBackgroundImage,
                  selected: image != null,
                  onTap: _pickImage,
                  preview: image == null
                      ? icon(Icons.add_photo_alternate_outlined)
                      : MxcImage(
                          key: ValueKey(image),
                          uri: image,
                          cacheKey: image.toString(),
                          width: _BackgroundTile.width,
                          height: _BackgroundTile.height,
                          fit: BoxFit.cover,
                          isThumbnail: true,
                          placeholder: (_) =>
                              icon(Icons.add_photo_alternate_outlined),
                        ),
                ),
              ],
            ),
            section(l10n.seasonLookScene),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _BackgroundTile(
                  label: l10n.chatBackgroundCurrentSeason,
                  selected: current == const ChatBackground.season(),
                  onTap: () => _choose(const ChatBackground.season()),
                  preview: season(now),
                ),
                for (final s in Season.values)
                  _BackgroundTile(
                    label: seasonLabel(l10n, s),
                    selected: current == ChatBackground.season(s),
                    onTap: () => _choose(ChatBackground.season(s)),
                    preview: season(s),
                  ),
              ],
            ),
            section(l10n.chatBackgroundGradient),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < ChatBackground.gradientCount; i++)
                  _BackgroundTile(
                    label: l10n.chatBackgroundGradientNumber(i + 1),
                    showLabel: false,
                    selected: current == ChatBackground.gradient(i),
                    onTap: () => _choose(ChatBackground.gradient(i)),
                    preview: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: ChatBackground.gradientOf(
                          i,
                          theme.colorScheme,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Eine Kachel der Auswahl: Vorschau im Hochformat, darunter der Name. Die
/// gewählte bekommt einen Rahmen in der Grundfarbe und einen Haken.
class _BackgroundTile extends StatelessWidget {
  final String label;
  final bool showLabel;
  final bool selected;
  final VoidCallback onTap;
  final Widget preview;

  const _BackgroundTile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.preview,
    this.showLabel = true,
  });

  static const double width = 76;
  static const double height = 100;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AppConfig.borderRadius / 1.5);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curve,
                width: width,
                height: height,
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: selected ? 2.5 : 1,
                  ),
                ),
                decoration: BoxDecoration(borderRadius: radius),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    preview,
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: MotionPop(
                        visible: selected,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (showLabel) ...[
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
