import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'bridge_status.dart';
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
            asset: 'telegram',
            title: 'Telegram',
            subtitle:
                'QR-Code im Chat mit dem Bot, dann in Telegram unter '
                'Geräte → Desktop-Gerät verbinden scannen (braucht die '
                'Telegram-Bridge auf dem Server)',
            onTap: () => _sendToBot(context, 'telegrambot', ['login qr']),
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
            onTap: () => _sendToBot(context, 'emailbot', ['login gmail']),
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
          _NetworkTile(
            asset: 'steam',
            title: 'Steam',
            subtitle:
                'QR-Code im Chat mit dem Bot, dann in der Steam-App unter '
                'Steam Guard → QR-Code scannen',
            onTap: () => _sendToBot(context, 'steambot', ['login qr']),
          ),
          _NetworkTile(
            asset: 'teamspeak',
            title: 'TeamSpeak',
            subtitle:
                'Text-Chat des TeamSpeak-Servers: jeder Kanal wird ein Raum, '
                'dazu Server-Chat und private Nachrichten. Der Query-Login '
                'liegt auf dem Server, im Chat ist nichts einzugeben',
            onTap: () => _sendToBot(context, 'teamspeakbot', ['login']),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Auch zum Neu-Verbinden, wenn ein Netz die Verbindung verloren '
              'hat. Bestehende Chats bleiben erhalten.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          // Messenger: Debug-Zustand der Bridges, Befehle nur auf Tipp.
          const BridgeStatusSection(),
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
  final messenger = ScaffoldMessenger.of(context);
  final botId = '@$botLocalpart:${client.userID!.domain}';
  if (!await bridgeBotExists(client, botId)) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${ChatNetwork.ofUserId('@${botLocalpart.replaceFirst(RegExp(r'bot$'), '')}_:').label} '
          'ist auf dem Server noch nicht eingerichtet.',
        ),
      ),
    );
    return;
  }
  if (!context.mounted) return;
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
///
/// Als Antwort zählt nur eine Nachricht des Bots, die der Server nach dem
/// Befehl einsortiert hat: Ein neuer Bot-Chat beginnt mit einer Begrüßung,
/// die sonst als Antwort durchginge. Verschlüsselte Antworten werden
/// entschlüsselt, auch wenn ihr Schlüssel erst etwas später kommt.
Future<String> bridgeCommandReply(
  Client client,
  String botLocalpart,
  String command, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final botId = '@$botLocalpart:${client.userID!.domain}';
  final room = await _botDirectChat(client, botId);
  // Messenger: Antworten auf Befehle der App sollen keine Mitteilungen
  // auslösen (am 15.12.2026 kamen sonst Dutzende von Steam), auch nicht als
  // Push auf andere Geräte. Die Regel gilt auf dem Server für alle Geräte.
  if (room.pushRuleState != PushRuleState.dontNotify) {
    await room
        .setPushRuleState(PushRuleState.dontNotify)
        .catchError((Object e) => Logs().w('Bot-Chat nicht stumm', e));
  }
  final candidates = <Event>[];
  final completer = Completer<Event>();
  DateTime? commandAt;
  void consider(Event e) {
    final at = commandAt;
    if (at == null || completer.isCompleted) return;
    if (!e.originServerTs.isBefore(at)) completer.complete(e);
  }

  final sub = client.onTimelineEvent.stream
      .where(
        (e) =>
            e.roomId == room.id &&
            e.senderId == botId &&
            (e.type == EventTypes.Message || e.type == EventTypes.Encrypted),
      )
      .listen((e) async {
        final event = await _decryptedBotEvent(client, e);
        if (event == null) return;
        candidates.add(event);
        consider(event);
      });
  try {
    final eventId = await room.sendTextEvent(
      command,
      parseMarkdown: false,
      parseCommands: false,
    );
    if (eventId == null) throw Exception('Befehl an $botId nicht gesendet');
    final own = await client.getOneRoomEvent(room.id, eventId);
    commandAt = own.originServerTs;
    candidates.forEach(consider);
    final event = await completer.future.timeout(timeout);
    // Messenger: Die Antwort auf einen Befehl der App ist gelesen; sonst
    // taucht der Bot-Chat in der Chatliste auf (siehe isBridgeBotChat).
    unawaited(
      room
          .setReadMarker(event.eventId, mRead: event.eventId)
          .catchError(
            (Object e) => Logs().w('Lesemarke im Bot-Chat nicht gesetzt', e),
          ),
    );
    return '${event.body}\n${event.formattedText}';
  } finally {
    await sub.cancel();
  }
}

/// [event] entschlüsselt, wenn nötig; wartet bis zu zehn Sekunden auf den
/// Schlüssel. Null, wenn es keine Textnachricht ist oder offen bleibt.
Future<Event?> _decryptedBotEvent(Client client, Event event) async {
  var e = event;
  for (var i = 0; e.type == EventTypes.Encrypted && i < 10; i++) {
    if (i > 0) await Future.delayed(const Duration(seconds: 1));
    final encryption = client.encryption;
    if (encryption == null) return null;
    try {
      e = await encryption.decryptRoomEvent(event);
    } catch (_) {}
  }
  return e.type == EventTypes.Message ? e : null;
}

final _botExists = <String, bool>{};

/// Ob es den Bot einer Bridge auf dem Server gibt, je Sitzung einmal
/// gefragt: Sitzt er in einem Raum, sonst sein Profil (höchstens fünf
/// Sekunden). Ohne Antwort false, aber nicht gemerkt.
Future<bool> bridgeBotExists(Client client, String botId) async {
  final known = _botExists[botId];
  if (known != null) return known;
  // Nur ein Bot, der einem Raum beigetreten ist, zählt; eingeladen ist auch
  // ein Nutzer, den es nicht gibt (so ein Rest vom ersten Versuch).
  final inRoom = client.rooms.any(
    (r) =>
        r.membership == Membership.join &&
        r.getState(EventTypes.RoomMember, botId)?.content['membership'] ==
            'join',
  );
  if (inRoom) return _botExists[botId] = true;
  try {
    await client
        .request(
          RequestType.GET,
          '/client/v3/profile/${Uri.encodeComponent(botId)}',
        )
        .timeout(const Duration(seconds: 5));
    return _botExists[botId] = true;
  } on MatrixException catch (e) {
    Logs().i('Bot $botId: ${e.errcode}');
    if (e.error == MatrixError.M_NOT_FOUND) {
      unawaited(_leaveDeadBotChats(client, botId));
      return _botExists[botId] = false;
    }
    return false;
  } catch (e) {
    Logs().w('Bot $botId nicht geprüft', e);
    return false;
  }
}

/// Räumt Chats weg, die die App mit einem Bot angelegt hat, den es nicht gibt
/// (er ist nur eingeladen, außer einem selbst ist niemand drin).
Future<void> _leaveDeadBotChats(Client client, String botId) async {
  for (final room in client.rooms.toList()) {
    if (room.membership != Membership.join) continue;
    final bot = room.getState(EventTypes.RoomMember, botId);
    if (bot?.content['membership'] != 'invite') continue;
    if (room.summary.mJoinedMemberCount != null &&
        room.summary.mJoinedMemberCount! > 1) {
      continue;
    }
    try {
      await room.leave();
      Logs().i('Chat mit $botId verlassen (Bot gibt es nicht): ${room.id}');
    } catch (e) {
      Logs().w('Chat mit $botId nicht verlassen', e);
    }
  }
}

/// Bot-Chats einer Bridge, in denen man selbst ist: höchstens zwei
/// Mitglieder, der Bot ist drin, kein Space und kein Portal (Räume mit
/// `m.bridge`, etwa ein TeamSpeak-Kanal ohne Geisternutzer). Nur dort nimmt
/// eine Bridge Befehle ohne Präfix an. Der Chat mit der neuesten Nachricht
/// zuerst: Verlassene Chats (auch wenn m.direct noch auf sie zeigt) zählen
/// nicht.
List<Room> bridgeBotChats(Client client, String botId) {
  bool botJoined(Room r) {
    final membership = r
        .getState(EventTypes.RoomMember, botId)
        ?.content['membership'];
    // Mit lazy loading fehlt der Bot manchmal im lokalen Zustand; dann
    // reicht, dass der Server ihn als Mitglied nennt.
    if (membership != null) return membership == 'join';
    return r.summary.mHeroes?.contains(botId) ?? false;
  }

  return client.rooms
      .where(
        (r) =>
            r.membership == Membership.join &&
            !r.isSpace &&
            !r.states.containsKey('m.bridge') &&
            !r.states.containsKey('uk.half-shot.bridge') &&
            (r.summary.mJoinedMemberCount ?? 0) <= 2 &&
            botJoined(r),
      )
      .toList()
    ..sort(
      (a, b) => (b.lastEvent?.originServerTs ?? DateTime(0)).compareTo(
        a.lastEvent?.originServerTs ?? DateTime(0),
      ),
    );
}

/// Der Direktchat mit dem Bot, sobald der Bot drin ist: Sonst bekäme er den
/// Schlüssel der verschlüsselten Nachricht nicht. Nimmt einen vorhandenen
/// Chat nur mit dem Bot (siehe [bridgeBotChats]), auch wenn er nicht als
/// m.direct markiert ist (etwa der aus der Anmeldung per QR); sonst legte
/// jeder Befehl einen neuen an.
Future<Room> _botDirectChat(Client client, String botId) async {
  var room = bridgeBotChats(client, botId).firstOrNull;
  if (room == null) {
    // Ohne Bridge auf dem Server gäbe es den Bot nicht; dann keinen Raum mit
    // einem Nutzer anlegen, den es nicht gibt.
    if (!await bridgeBotExists(client, botId)) {
      throw Exception(
        'Die Bridge für ${botId.localpart} ist auf dem Server nicht '
        'eingerichtet.',
      );
    }
    final roomId = await client.startDirectChat(botId);
    room = client.getRoomById(roomId)!;
  }
  final r = room;
  bool botJoined() =>
      r.getParticipants([Membership.join]).any((u) => u.id == botId);
  if (!botJoined()) {
    await client.onSync.stream
        .firstWhere((_) => botJoined())
        .timeout(const Duration(seconds: 30));
  }
  return r;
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
