import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: Kopfzeile „Weitergeleitet“ über einer weitergeleiteten
/// Nachricht, wie in WhatsApp: Pfeil und kursiver Text, kleiner als die
/// Nachricht. Ersetzt die englische Marke „↷ Forwarded“ der WhatsApp-Bridge
/// (utils/forwarded_notice.dart).
class ForwardedLabel extends StatelessWidget {
  final Color color;

  const ForwardedLabel({required this.color, super.key});

  @override
  Widget build(BuildContext context) {
    const fontSize = AppConfig.messageFontSize * 0.85;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.shortcut, size: fontSize + 2, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            L10n.of(context).messageForwarded,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }
}
