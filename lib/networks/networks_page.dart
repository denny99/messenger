import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/room_push_rule_state_extension.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'bridge_status.dart';
import 'discord_login_page.dart';
import 'google_chat_login_page.dart';
import 'login_texts.dart';
import 'network_accounts.dart';
import 'network_login_page.dart';
import 'provisioning.dart';

/// Netze verbinden: alle Bridges auf dem eigenen Server mit ihren Konten und
/// deren Zustand, Verbinden und Trennen, ohne dass man je einen Bot-Chat
/// sieht.
///
/// bridgev2-Bridges (WhatsApp, Signal, Telegram, Steam, E-Mail, Zuhause,
/// TeamSpeak) spricht die Seite über die Provisioning-API an
/// (`provisioning.dart`). Discord (v0.7) und Google Chat (Python) kennen die
/// API nicht: Dort gehen Befehle stumm in den Bot-Chat, die Anmeldung läuft
/// im App-Fenster ([connectDiscord], [connectGoogleChat]).
class NetworksPage extends StatefulWidget {
  const NetworksPage({super.key});

  @override
  State<NetworksPage> createState() => _NetworksPageState();
}

class _NetworksPageState extends State<NetworksPage> {
  final _overviews = <String, NetworkOverview>{};
  final _loading = <String>{};
  bool _started = false;

  Client get _client => Matrix.of(context).client;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Beim Öffnen nur, was nichts in einen Bot-Chat schickt: die API und
    // gespeicherte Stände.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  Future<void> _loadAll({bool viaBotChat = false}) => Future.wait([
    for (final s in networkSpecs) _load(s, viaBotChat: viaBotChat),
  ]);

  Future<void> _load(NetworkSpec spec, {bool viaBotChat = false}) async {
    if (_loading.contains(spec.botLocalpart)) return;
    final client = _client;
    final store = Matrix.of(context).store;
    setState(() => _loading.add(spec.botLocalpart));
    NetworkOverview overview;
    try {
      overview = await loadNetworkOverview(
        client,
        store,
        spec,
        viaBotChat: viaBotChat,
      );
    } catch (e) {
      Logs().w('Stand von ${spec.label} nicht geladen', e);
      overview = NetworkOverview(spec: spec, error: '$e');
    }
    if (!mounted) return;
    setState(() {
      _loading.remove(spec.botLocalpart);
      _overviews[spec.botLocalpart] = overview;
    });
  }

  Future<void> _connect(NetworkSpec spec) async {
    final overview = _overviews[spec.botLocalpart];
    if (!spec.usesProvisioning) {
      final ok = spec.botLocalpart == 'discordbot'
          ? await connectDiscord(context)
          : await connectGoogleChat(context);
      if (ok && mounted) await _load(spec, viaBotChat: true);
      return;
    }
    if (overview == null || overview.flows.isEmpty) return;
    final flow = overview.flows.length == 1
        ? overview.flows.single
        : await _pickFlow(spec, overview.flows);
    if (flow == null || !mounted) return;
    final connected = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            NetworkLoginPage(client: _client, spec: spec, flow: flow),
      ),
    );
    if (mounted) {
      await _load(spec);
      if (connected == true && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${spec.label} verbunden')));
      }
    }
  }

  Future<BridgeLoginFlow?> _pickFlow(
    NetworkSpec spec,
    List<BridgeLoginFlow> flows,
  ) => showModalBottomSheet<BridgeLoginFlow>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              '${spec.label}: wie anmelden?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final flow in flows)
            ListTile(
              title: Text(
                loginFlowLabel(L10n.of(context), flow, slug: spec.slug),
              ),
              subtitle: switch (loginFlowDescription(
                L10n.of(context),
                spec.slug,
                flow,
              )) {
                final d? => Text(d),
                null => null,
              },
              trailing: const Icon(Icons.chevron_right_outlined),
              onTap: () => Navigator.of(context).pop(flow),
            ),
        ],
      ),
    ),
  );

  Future<void> _disconnect(
    NetworkOverview overview,
    NetworkAccount account,
  ) async {
    final spec = overview.spec;
    final answer = await showOkCancelAlertDialog(
      context: context,
      title: '${account.title} trennen?',
      message:
          'Die Bridge meldet das Konto bei ${spec.label} ab. Die Chats bleiben '
          'stehen, neue Nachrichten kommen aber erst wieder, wenn du es neu '
          'verbindest.',
      okLabel: 'Trennen',
      cancelLabel: 'Abbrechen',
      isDestructive: true,
    );
    if (answer != OkCancelResult.ok || !mounted) return;
    final result = await showFutureLoadingDialog(
      context: context,
      future: () => disconnectAccount(_client, overview, account),
    );
    if (!mounted) return;
    if (result.error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${account.title} getrennt')));
    }
    await _load(spec, viaBotChat: overview.source == NetworkSource.botChat);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: () => context.go('/rooms/settings')),
        ),
        title: const Text('Netze verbinden'),
        actions: [
          IconButton(
            tooltip: 'Alle prüfen',
            icon: const Icon(Icons.refresh_outlined),
            onPressed: _loading.isEmpty
                ? () => _loadAll(viaBotChat: true)
                : null,
          ),
        ],
      ),
      body: ListView(
        children: [
          for (final spec in networkSpecs) ...[
            _NetworkSection(
              spec: spec,
              overview: _overviews[spec.botLocalpart],
              loading: _loading.contains(spec.botLocalpart),
              onConnect: () => _connect(spec),
              onDisconnect: _disconnect,
            ),
            const Divider(height: 1),
          ],
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Die App fragt die Bridges direkt; Bot-Chats braucht es dafür '
              'nicht. Discord und Google Chat können das nicht: Für sie '
              'schickt „Alle prüfen“ (oben) je einen stummen Befehl an ihren '
              'Bot. Trennen meldet ein Konto nur in der Bridge ab, die Chats '
              'bleiben erhalten.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _NetworkSection extends StatelessWidget {
  final NetworkSpec spec;
  final NetworkOverview? overview;
  final bool loading;
  final VoidCallback onConnect;
  final void Function(NetworkOverview, NetworkAccount) onDisconnect;

  const _NetworkSection({
    required this.spec,
    required this.overview,
    required this.loading,
    required this.onConnect,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = overview;
    final subtitle = o == null
        ? 'Lädt …'
        : [
            o.summary,
            if (o.provisioningUnavailable)
              o.checkedAt == null
                  ? 'Bridge-API von hier aus nicht erreichbar'
                  : 'Bridge-API von hier aus nicht erreichbar, Stand aus dem Bot-Chat',
            if (o.source == NetworkSource.botChat && o.checkedAt != null)
              'Geprüft ${_when(o.checkedAt!)}',
          ].join('\n');
    final connected = o?.connected ?? false;
    final connectLabel = switch (spec.botLocalpart) {
      'teamspeakbot' when connected => 'Neu verbinden',
      'discordbot' || 'googlechatbot' when connected => 'Neu anmelden',
      _ when connected => 'Weiteres Konto verbinden',
      _ => 'Verbinden',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: CircleAvatar(
            backgroundImage: AssetImage('assets/networks/${spec.asset}.png'),
          ),
          title: Text(spec.label),
          subtitle: Text(subtitle),
          isThreeLine: subtitle.contains('\n'),
          trailing: loading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : o == null
              ? null
              : healthIcon(theme, o.health),
        ),
        if (o != null)
          for (final account in o.accounts)
            ListTile(
              contentPadding: const EdgeInsets.only(left: 72, right: 8),
              dense: true,
              leading: healthIcon(theme, account.health, size: 20),
              title: Text(account.title),
              subtitle: Text(
                [
                  ?account.detail,
                  account.statusText,
                  ?account.problem,
                ].join(' · '),
              ),
              trailing: IconButton(
                tooltip: 'Trennen',
                icon: const Icon(Icons.link_off_outlined),
                onPressed: loading ? null : () => onDisconnect(o, account),
              ),
            ),
        if (o != null && !o.notConfigured)
          Padding(
            padding: const EdgeInsets.only(left: 64, bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: o.canConnect
                  ? TextButton.icon(
                      onPressed: loading ? null : onConnect,
                      icon: Icon(
                        connected
                            ? Icons.add_link_outlined
                            : Icons.link_outlined,
                      ),
                      label: Text(connectLabel),
                    )
                  : o.provisioningUnavailable
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
                      child: Text(
                        'Anmelden geht nur über die Bridge-API.',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}

/// Symbol in der Farbe des Zustands.
Widget healthIcon(ThemeData theme, BridgeHealth health, {double? size}) {
  final (icon, color) = switch (health) {
    BridgeHealth.ok => (Icons.check_circle_outline, Colors.green),
    BridgeHealth.pending => (Icons.sync_outlined, theme.colorScheme.primary),
    BridgeHealth.warning => (Icons.warning_amber_outlined, Colors.orange),
    BridgeHealth.error => (Icons.error_outline, theme.colorScheme.error),
    BridgeHealth.unknown => (
      Icons.radio_button_unchecked,
      theme.colorScheme.onSurfaceVariant,
    ),
  };
  return Icon(icon, color: color, size: size);
}

String _when(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final time = '${two(t.hour)}:${two(t.minute)}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) {
    return 'heute $time';
  }
  final year = t.year == now.year ? '' : '${t.year}';
  return 'am ${two(t.day)}.${two(t.month)}.$year $time';
}

/// Öffnet das Anmeldefenster und gibt die Cookies stumm an @googlechatbot.
/// `login-cookie` ersetzt eine alte Anmeldung, daher geht das auch zum
/// Neu-Anmelden. True, wenn die Bridge die Anmeldung angenommen hat.
Future<bool> connectGoogleChat(BuildContext context) async {
  final cookies = await Navigator.of(context).push<Map<String, String>>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const GoogleChatLoginPage(),
    ),
  );
  if (cookies == null || !context.mounted) return false;
  return _runHidden(context, 'googlechatbot', [
    'login-cookie ${jsonEncode(cookies)}',
  ]);
}

/// Öffnet das Anmeldefenster und gibt den Token stumm an @discordbot. Die
/// Bridge lehnt `login-token` ab, solange sie noch einen alten Token hat,
/// daher vorher `logout` (beendet nur die Verbindung der Bridge, die Räume
/// bleiben).
Future<bool> connectDiscord(BuildContext context) async {
  final token = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const DiscordLoginPage(),
    ),
  );
  if (token == null || !context.mounted) return false;
  return _runHidden(context, 'discordbot', [
    'logout',
    'login-token user $token',
  ]);
}

/// Schickt [commands] stumm an den Bot und zeigt die letzte Antwort kurz
/// an. Der Bot-Chat bleibt unsichtbar.
Future<bool> _runHidden(
  BuildContext context,
  String botLocalpart,
  List<String> commands,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await showFutureLoadingDialog(
    context: context,
    future: () async {
      var reply = '';
      for (final command in commands) {
        reply = await bridgeCommandReply(
          Matrix.of(context).client,
          botLocalpart,
          command,
          timeout: const Duration(seconds: 60),
        );
      }
      return reply.split('\n').first.trim();
    },
  );
  final reply = result.result;
  if (reply == null) return false;
  final failed = RegExp(
    r'fail|error|invalid|incorrect|fehl',
    caseSensitive: false,
  ).hasMatch(reply);
  messenger.showSnackBar(SnackBar(content: Text(reply)));
  return !failed;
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
        .setEffectivePushRuleState(PushRuleState.dontNotify)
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
    final own = await client.getOneRoomEvent(room.id, EventId(eventId));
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
    final roomId = await client.startDirectChat(UserId(botId));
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
