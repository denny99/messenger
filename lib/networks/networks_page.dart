import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'discord_login_page.dart';
import 'google_chat_login_page.dart';

/// Netze verbinden: Logins für die Bridges auf dem eigenen Server, die sich
/// nicht bequem per QR-Code im Chat mit dem Bot erledigen lassen.
class NetworksPage extends StatelessWidget {
  const NetworksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: () => context.go('/rooms/settings')),
        ),
        title: const Text('Netze verbinden'),
      ),
      body: ListView(
        children: [
          _NetworkTile(
            asset: 'whatsapp',
            title: 'WhatsApp',
            subtitle:
                'QR-Code im Chat mit dem Bot, dann in WhatsApp unter '
                'Verknüpfte Geräte scannen',
            onTap: () => _sendToBot(context, 'whatsappbot', ['login qr']),
          ),
          _NetworkTile(
            asset: 'signal',
            title: 'Signal',
            subtitle:
                'QR-Code im Chat mit dem Bot, dann in Signal unter '
                'Verknüpfte Geräte scannen',
            onTap: () => _sendToBot(context, 'signalbot', ['login']),
          ),
          _NetworkTile(
            asset: 'email',
            title: 'E-Mail',
            subtitle:
                'Anmelden im Chat mit dem Bot: Adresse, Passwort (die Bridge '
                'löscht die Nachricht gleich), dann Ordner wählen',
            onTap: () => _sendToBot(context, 'emailbot', ['login']),
          ),
          _NetworkTile(
            asset: 'email',
            title: 'Gmail',
            subtitle:
                'Google-Anmeldung (auch Google Workspace): im Chat mit dem '
                'Bot die Adresse senden, den Link öffnen und zulassen, dann '
                'die Adresse der nicht ladenden Seite mit '
                '„!matrimail oauth paste-code …“ zurückschicken',
            onTap: () =>
                _sendToBot(context, 'emailbot', ['login email-oauth-gmail']),
          ),
          _NetworkTile(
            asset: 'zuhause',
            title: 'Zuhause',
            subtitle:
                'Home Assistant und Hermes: im Chat mit dem Bot einen '
                'langlebigen Zugangstoken aus dem HA-Profil senden (die '
                'Bridge löscht die Nachricht gleich)',
            onTap: () => _sendToBot(context, 'zuhausebot', ['login']),
          ),
          _NetworkTile(
            asset: 'googlechat',
            title: 'Google Chat',
            subtitle:
                'Anmelden im App-Fenster, auch zum Neu-Anmelden, wenn '
                'Google die Sitzung beendet hat',
            onTap: () => connectGoogleChat(context),
          ),
          _NetworkTile(
            asset: 'discord',
            title: 'Discord',
            subtitle:
                'Anmelden im App-Fenster, auch zum Neu-Anmelden, wenn '
                'Discord den Token nicht mehr annimmt',
            onTap: () => connectDiscord(context),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Auch zum Neu-Verbinden, wenn ein Netz die Verbindung verloren '
              'hat. Bestehende Chats bleiben erhalten.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _NetworkTile extends StatelessWidget {
  final String asset;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _NetworkTile({
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    leading: CircleAvatar(
      backgroundImage: AssetImage('assets/networks/$asset.png'),
    ),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_outlined),
    onTap: onTap,
  );
}

/// Öffnet das Anmeldefenster und schickt die Cookies an @googlechatbot.
/// `login-cookie` ersetzt eine alte Anmeldung, daher geht das auch zum
/// Neu-Anmelden.
Future<void> connectGoogleChat(BuildContext context) async {
  final cookies = await Navigator.of(context).push<Map<String, String>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const GoogleChatLoginPage(),
    ),
  );
  if (cookies == null || !context.mounted) return;
  await _sendToBot(context, 'googlechatbot', [
    'login-cookie ${jsonEncode(cookies)}',
  ]);
}

/// Öffnet das Anmeldefenster und schickt den Token an @discordbot. Die Bridge
/// lehnt `login-token` ab, solange sie noch einen alten Token hat, daher
/// vorher `logout` (beendet nur die Verbindung der Bridge, die Räume bleiben).
Future<void> connectDiscord(BuildContext context) async {
  final token = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const DiscordLoginPage(),
    ),
  );
  if (token == null || !context.mounted) return;
  await _sendToBot(context, 'discordbot', [
    'logout',
    'login-token user $token',
  ]);
}

Future<void> _sendToBot(
  BuildContext context,
  String botLocalpart,
  List<String> commands,
) async {
  final client = Matrix.of(context).client;
  final router = GoRouter.of(context);
  final result = await showFutureLoadingDialog(
    context: context,
    future: () => sendBridgeCommands(client, botLocalpart, commands),
  );
  final roomId = result.result;
  if (roomId == null) return;
  router.go('/rooms/$roomId');
}

/// Schickt [command] in den Direktchat mit dem Bot einer Bridge und gibt
/// seine Antwort zurück: Text und HTML, durch einen Zeilenumbruch getrennt.
Future<String> bridgeCommandReply(
  Client client,
  String botLocalpart,
  String command, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final botId = '@$botLocalpart:${client.userID!.domain}';
  final room = await _botDirectChat(client, botId);
  final reply = client.onTimelineEvent.stream
      .firstWhere(
        (e) =>
            e.roomId == room.id &&
            e.senderId == botId &&
            e.type == EventTypes.Message,
      )
      .timeout(timeout);
  await room.sendTextEvent(command, parseMarkdown: false, parseCommands: false);
  final event = await reply;
  // Messenger: Die Antwort auf einen Befehl der App ist gelesen; sonst taucht
  // der Bot-Chat in der Chatliste auf (siehe isBridgeBotChat).
  unawaited(
    room
        .setReadMarker(event.eventId, mRead: event.eventId)
        .catchError(
          (Object e) => Logs().w('Lesemarke im Bot-Chat nicht gesetzt', e),
        ),
  );
  return '${event.body}\n${event.formattedText}';
}

/// Der Direktchat mit dem Bot, sobald der Bot drin ist: Sonst bekäme er den
/// Schlüssel der verschlüsselten Nachricht nicht.
Future<Room> _botDirectChat(Client client, String botId) async {
  final roomId = await client.startDirectChat(botId);
  final room = client.getRoomById(roomId)!;
  bool botJoined() =>
      room.getParticipants([Membership.join]).any((u) => u.id == botId);
  if (!botJoined()) {
    await client.onSync.stream
        .firstWhere((_) => botJoined())
        .timeout(const Duration(seconds: 30));
  }
  return room;
}

/// Schickt [commands] nacheinander in den Direktchat mit dem Bot einer Bridge
/// und gibt die Raum-ID zurück. Legt den Chat an, falls es ihn noch nicht
/// gibt, und wartet, bis der Bot beigetreten ist: Sonst bekäme er den
/// Schlüssel der verschlüsselten Nachricht nicht. Vor jedem weiteren Befehl
/// wartet es auf die Antwort des Bots.
Future<String> sendBridgeCommands(
  Client client,
  String botLocalpart,
  List<String> commands,
) async {
  final botId = '@$botLocalpart:${client.userID!.domain}';
  final room = await _botDirectChat(client, botId);
  final roomId = room.id;
  for (var i = 0; i < commands.length; i++) {
    final isLast = i == commands.length - 1;
    final reply = isLast
        ? null
        : client.onTimelineEvent.stream
              .firstWhere(
                (e) =>
                    e.roomId == roomId &&
                    e.senderId == botId &&
                    {EventTypes.Message, EventTypes.Encrypted}.contains(e.type),
              )
              .timeout(const Duration(seconds: 20));
    await room.sendTextEvent(
      commands[i],
      parseMarkdown: false,
      parseCommands: false,
    );
    if (reply != null) await reply;
  }
  return roomId;
}
