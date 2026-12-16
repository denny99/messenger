import 'dart:math';

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/pages/chat/events/html_message.dart';
import 'package:fluffychat/utils/url_launcher.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Messenger (Medien): Breite (und längste Seite) eines Bilds mit Text.
/// Ein langer Bildtext auf 256 Breite wird eine schmale Säule; daher bis
/// 400 breit, so weit der Verlauf neben Bild und Rändern Platz hat, nie
/// schmaler als bisher.
double captionedImageSize(double timelineWidth) {
  if (!timelineWidth.isFinite) return 400;
  return min(400, max(256, timelineWidth - 112));
}

/// Messenger (Medien): Text unter einem Bild oder Video, formatiert wie eine
/// Textnachricht. Bridges (WhatsApp) schicken fetten Text als HTML; der
/// reine Text aus dem SDK machte daraus sichtbare `**…**`.
class FileCaption extends StatelessWidget {
  final Event event;

  /// Der reine Text ([FileDescriptionExtension.fileDescription]).
  final String text;
  final Color textColor;
  final Color? linkColor;

  const FileCaption({
    required this.event,
    required this.text,
    required this.textColor,
    required this.linkColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final linkStyle = TextStyle(
      color: linkColor,
      fontSize: AppConfig.messageFontSize,
      decoration: TextDecoration.underline,
      decorationColor: linkColor,
    );
    void open(LinkableElement url) => UrlLauncher(context, url.url).launchUrl();
    if (AppSettings.renderHtml.value && event.isRichMessage) {
      return HtmlMessage(
        html: event.formattedText,
        room: event.room,
        textColor: textColor,
        fontSize: AppConfig.messageFontSize,
        linkStyle: linkStyle,
        onOpen: open,
        eventId: event.eventId,
      );
    }
    // Ohne Formatierung wie eine Textnachricht: der Text, wie er kam
    // (`*fett*` aus WhatsApp), nicht der aus dem HTML gerechnete.
    return Linkify(
      text: event.isRichMessage
          ? event.content.tryGet<String>('body') ?? text
          : text,
      textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
      style: TextStyle(color: textColor, fontSize: AppConfig.messageFontSize),
      options: const LinkifyOptions(humanize: false),
      linkStyle: linkStyle,
      onOpen: open,
    );
  }
}
