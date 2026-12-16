import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger (Netzfarbe): Farbe eines Netzes für den Streifen an den Blasen
/// im gemischten Personen-Chat. Die Markenfarben stehen in [AppColors];
/// E-Mail nimmt `tertiary`, Matrix und Zuhause die Grundfarbe des Themes.
Color channelColor(ThemeData theme, ChatNetwork network) {
  final colors = theme.appColors;
  return switch (network) {
    ChatNetwork.whatsapp => colors.networkWhatsapp,
    ChatNetwork.signal => colors.networkSignal,
    ChatNetwork.telegram => colors.networkTelegram,
    ChatNetwork.discord => colors.networkDiscord,
    ChatNetwork.googleChat => colors.networkGoogleChat,
    ChatNetwork.steam => colors.networkSteam,
    ChatNetwork.teamspeak => colors.networkTeamspeak,
    ChatNetwork.claudeCode => colors.networkClaude,
    ChatNetwork.email => theme.colorScheme.tertiary,
    ChatNetwork.zuhause || ChatNetwork.matrix => theme.colorScheme.primary,
  };
}

/// Bekommen die Blasen von [chat] einen Streifen in der Farbe ihres Netzes?
/// Nur, wenn die Person über mehr als ein Netz erreichbar ist (bei einem Netz
/// sagt die Farbe nichts) und die Einstellung „Netzfarbe an Nachrichten“ an
/// ist. Zwei Chats im selben Netz (etwa zwei Nummern) zählen als eins.
bool showChannelStripes(PersonChat chat, {bool? enabled}) =>
    (enabled ?? AppSettings.channelStripes.value) &&
    chat.chats.map((c) => c.network).toSet().length > 1;
