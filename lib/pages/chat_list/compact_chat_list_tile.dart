import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: Zeile der kompakten Chatliste (mittlere Fensterbreiten, siehe
/// FluffyThemes.isCompactChatList): nur Bild, Name und rechts die Plakette
/// für Ungelesenes, ohne Zeit, Vorschau und Netz-Logos.
class CompactChatListTile extends StatelessWidget {
  /// Größe des Bildes in der kompakten Zeile.
  static const double avatarSize = 32;

  final Widget avatar;
  final String name;
  final bool activeChat;
  final bool unread;
  final bool muted;

  /// Plakette für Ungelesenes, klappt weich auf und zu; null = keine.
  final Widget? unreadBadge;

  /// Kleines Zeichen hinter dem Namen (z. B. Geburtstag); null = keines.
  final Widget? nameSuffix;

  final void Function() onTap;
  final void Function(BuildContext context, [Offset? globalPosition])?
  onLongPress;

  const CompactChatListTile({
    required this.avatar,
    required this.name,
    required this.onTap,
    this.activeChat = false,
    this.unread = false,
    this.muted = false,
    this.unreadBadge,
    this.nameSuffix,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onLongPress = this.onLongPress;
    final backgroundColor = activeChat
        ? theme.colorScheme.secondaryContainer
        : null;
    final nameSuffix = this.nameSuffix;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      // Die Auswahl blendet über, wie in der breiten Liste.
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: backgroundColor ?? theme.canvasColor),
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        builder: (context, color, child) => Material(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
          clipBehavior: Clip.hardEdge,
          color: color,
          child: child,
        ),
        child: GestureDetector(
          onLongPressStart: onLongPress == null
              ? null
              : (details) {
                  HapticFeedback.heavyImpact();
                  onLongPress.call(context, details.globalPosition);
                },
          // Web context menu conflicts with native one
          onSecondaryTapDown: kIsWeb || onLongPress == null
              ? null
              : (details) => onLongPress.call(context, details.globalPosition),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  SizedBox.square(dimension: avatarSize, child: avatar),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MotionTextStyle(
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: unread ? FontWeight.bold : null,
                        color: muted
                            ? theme.colorScheme.onSurfaceVariant
                            : theme.colorScheme.onSurface,
                      ),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      ),
                    ),
                  ),
                  if (nameSuffix != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: nameSuffix,
                    ),
                  MotionReveal(
                    axis: Axis.horizontal,
                    alignment: Alignment.centerLeft,
                    child: unreadBadge == null
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: unreadBadge,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
