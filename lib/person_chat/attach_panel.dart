import 'package:fluffychat/pages/chat/attachments/add_attachment_menu.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Eingabe): die Fenster, die über der Eingabe schweben, eins zur
/// Zeit: Emojis/Sticker/GIFs, Anhängen (⊕), die Kanalwahl und die
/// Sendeoptionen am Senden-Knopf.
enum ComposerPanel { emojis, attach, channel, send }

/// Ein Eintrag im Fenster „Anhängen“.
typedef AttachPanelItem = ({
  AddPopupMenuActions action,
  IconData icon,
  Color? color,
  String label,
});

/// Einträge im Fenster „Anhängen“, wie bei WhatsApp und Signal: am Handy
/// mit Kamera, Videoaufnahme und Standort, am Desktop nur Dateien und
/// Abstimmung.
List<AttachPanelItem> attachPanelItems({bool? mobile}) {
  final phone = mobile ?? PlatformInfos.isMobile;
  return [
    (
      action: AddPopupMenuActions.media,
      icon: Icons.photo_library,
      color: const Color(0xFF5B9CF6),
      label: phone ? 'Fotos' : 'Fotos & Videos',
    ),
    if (phone)
      (
        action: AddPopupMenuActions.photoCamera,
        icon: Icons.photo_camera,
        color: null,
        label: 'Kamera',
      ),
    if (phone)
      (
        action: AddPopupMenuActions.location,
        icon: Icons.location_on,
        color: const Color(0xFF4CC38A),
        label: 'Standort',
      ),
    (
      action: AddPopupMenuActions.file,
      icon: Icons.insert_drive_file,
      color: const Color(0xFF3F8FDB),
      label: 'Dokument',
    ),
    (
      action: AddPopupMenuActions.poll,
      icon: Icons.bar_chart_rounded,
      color: const Color(0xFFF2B33D),
      label: 'Abstimmung',
    ),
    if (phone) _videoItem,
  ];
}

const _videoItem = (
  action: AddPopupMenuActions.videoCamera,
  icon: Icons.videocam,
  color: Color(0xFFE5484D),
  label: 'Video',
);

/// Was ein Knopf beim Halten wird: die Kamera zum Video (Wunsch von Denny,
/// 16.12.2026). Halten zeigt das Video-Symbol, Loslassen startet die
/// Videoaufnahme.
AttachPanelItem? attachHoldItem(AddPopupMenuActions action) =>
    action == AddPopupMenuActions.photoCamera ? _videoItem : null;

/// Das Fenster „Anhängen“: runde Knöpfe mit Beschriftung, vier je Reihe.
class AttachPanel extends StatelessWidget {
  final ValueChanged<AddPopupMenuActions> onSelected;

  /// Nur für Tests; sonst nach Gerät.
  final bool? mobile;

  const AttachPanel({required this.onSelected, this.mobile, super.key});

  static const columns = 4;

  @override
  Widget build(BuildContext context) {
    final items = attachPanelItems(mobile: mobile);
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
                              hold: attachHoldItem(items[i].action),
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

class _AttachButton extends StatefulWidget {
  final AttachPanelItem item;

  /// Was der Knopf beim Halten wird; null: Halten tut nichts.
  final AttachPanelItem? hold;
  final ValueChanged<AddPopupMenuActions> onSelected;

  const _AttachButton({
    required this.item,
    required this.hold,
    required this.onSelected,
  });

  @override
  State<_AttachButton> createState() => _AttachButtonState();
}

class _AttachButtonState extends State<_AttachButton> {
  bool _holding = false;

  void _setHolding(bool holding) {
    if (_holding != holding) setState(() => _holding = holding);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hold = widget.hold;
    final item = _holding && hold != null ? hold : widget.item;
    return GestureDetector(
      onLongPressStart: hold == null
          ? null
          : (_) {
              HapticFeedback.mediumImpact();
              _setHolding(true);
            },
      onLongPressEnd: hold == null
          ? null
          : (_) {
              _setHolding(false);
              widget.onSelected(hold.action);
            },
      onLongPressCancel: hold == null ? null : () => _setHolding(false),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => widget.onSelected(widget.item.action),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: _holding
                      ? theme.colorScheme.errorContainer
                      : theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: Icon(
                    item.icon,
                    key: ValueKey(item.icon),
                    size: 30,
                    color: item.color ?? theme.colorScheme.onSurface,
                  ),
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
