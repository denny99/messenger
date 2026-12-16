import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Eingabe): die Fenster, die über der Eingabe schweben, eins zur
/// Zeit: Emojis/Sticker/GIFs, Anhängen (⊕), die Kanalwahl und die
/// Sendeoptionen am Senden-Knopf.
enum ComposerPanel { emojis, attach, channel, mailbox, send }

/// Ein Eintrag im Fenster „Anhängen“. [color] wählt die Symbolfarbe aus
/// [AppColors]; ohne sie ist das Symbol `onSurface`.
typedef AttachPanelItem = ({
  AddPopupMenuActions action,
  IconData icon,
  Color Function(AppColors colors)? color,
  String label,
});

/// Einträge im Fenster „Anhängen“, wie bei WhatsApp und Signal: am Handy
/// mit Kamera, Videoaufnahme und Standort, am Desktop nur Dateien und
/// Abstimmung.
List<AttachPanelItem> attachPanelItems(L10n l10n, {bool? mobile}) {
  final phone = mobile ?? PlatformInfos.isMobile;
  return [
    (
      action: AddPopupMenuActions.media,
      icon: Icons.photo_library,
      color: (c) => c.attachMedia,
      label: phone
          ? l10n.personChatAttachPhotos
          : l10n.personChatAttachPhotosVideos,
    ),
    if (phone)
      (
        action: AddPopupMenuActions.photoCamera,
        icon: Icons.photo_camera,
        color: null,
        label: l10n.personChatAttachCamera,
      ),
    if (phone)
      (
        action: AddPopupMenuActions.location,
        icon: Icons.location_on,
        color: (c) => c.attachLocation,
        label: l10n.personChatAttachLocation,
      ),
    (
      action: AddPopupMenuActions.file,
      icon: Icons.insert_drive_file,
      color: (c) => c.attachDocument,
      label: l10n.personChatAttachDocument,
    ),
    (
      action: AddPopupMenuActions.poll,
      icon: Icons.bar_chart_rounded,
      color: (c) => c.attachPoll,
      label: l10n.personChatAttachPoll,
    ),
    if (phone)
      (
        action: AddPopupMenuActions.videoCamera,
        icon: Icons.videocam,
        color: (c) => c.attachVideo,
        label: l10n.personChatAttachVideo,
      ),
  ];
}

/// Das Fenster „Anhängen“: runde Knöpfe mit Beschriftung, vier je Reihe.
class AttachPanel extends StatelessWidget {
  final ValueChanged<AddPopupMenuActions> onSelected;

  /// Nur für Tests; sonst nach Gerät.
  final bool? mobile;

  const AttachPanel({required this.onSelected, this.mobile, super.key});

  static const columns = 4;

  @override
  Widget build(BuildContext context) {
    final items = attachPanelItems(L10n.of(context), mobile: mobile);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var start = 0; start < items.length; start += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = start; i < start + columns; i++)
                    Expanded(
                      child: i < items.length
                          ? _AttachButton(
                              item: items[i],
                              onSelected: onSelected,
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AttachButton extends StatelessWidget {
  final AttachPanelItem item;
  final ValueChanged<AddPopupMenuActions> onSelected;

  const _AttachButton({required this.item, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Messenger (Bewegung): kleiner beim Drücken, größer mit der Maus.
    return PressScale(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onSelected(item.action),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.icon,
                  size: 30,
                  color:
                      item.color?.call(theme.appColors) ??
                      theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Messenger (Eingabe): die Kamera neben der Eingabe. Tippen nimmt ein Foto
/// auf; halten zeigt die Videokamera, beim Loslassen startet die Kamera im
/// Videomodus, wie bei der Kachel im Fenster „Anhängen“. Ohne Tooltip: der
/// würde auf dem Handy das lange Drücken für sich nehmen.
class CameraHoldButton extends StatefulWidget {
  final VoidCallback onPhoto;
  final VoidCallback onVideo;

  const CameraHoldButton({
    required this.onPhoto,
    required this.onVideo,
    super.key,
  });

  @override
  State<CameraHoldButton> createState() => _CameraHoldButtonState();
}

class _CameraHoldButtonState extends State<CameraHoldButton> {
  bool _holding = false;

  void _setHolding(bool value) {
    if (_holding != value) setState(() => _holding = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onLongPressStart: (_) {
        HapticFeedback.mediumImpact();
        _setHolding(true);
      },
      onLongPressEnd: (_) {
        _setHolding(false);
        widget.onVideo();
      },
      onLongPressCancel: () => _setHolding(false),
      child: IconButton(
        onPressed: widget.onPhoto,
        style: _holding
            ? IconButton.styleFrom(
                backgroundColor: theme.colorScheme.errorContainer,
              )
            : null,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: Icon(
            _holding ? Icons.videocam : Icons.camera_alt_outlined,
            key: ValueKey(_holding),
            color: _holding ? theme.colorScheme.onErrorContainer : null,
          ),
        ),
      ),
    );
  }
}
