import 'package:material_ui/material_ui.dart';

import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

/// Raum-State, den die TeamSpeak-Bridge in jeden gespiegelten Kanal (und den
/// Server-Chat) legt: `url` (ts3server://host?port=…&channel=…&cid=…),
/// `host`, `port`, `channel_id`, `channel_path`, `server_name`. Ohne Passwort.
const teamspeakChannelStateType = 'com.deltastone.teamspeak.channel';

/// Der Join-Link eines Raums, oder null. Nur `ts3server://` mit Host, und nur,
/// wenn der Bot der Bridge (`@teamspeakbot`) den State gesetzt hat: Sonst
/// könnte jeder mit Rechten im Raum der App einen beliebigen Link unterschieben.
Uri? teamspeakJoinUri(Room room) {
  final state = room.getState(teamspeakChannelStateType);
  if (state == null) return null;
  if (!state.senderId.startsWith('@teamspeakbot:')) return null;
  final url = state.content.tryGet<String>('url');
  if (url == null) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'ts3server' || uri.host.isEmpty) {
    return null;
  }
  return uri;
}

/// Ist der Link ein Kanal (nicht nur der Server)?
bool _isChannel(Room room) =>
    (room
            .getState(teamspeakChannelStateType)
            ?.content
            .tryGet<int>('channel_id') ??
        0) >
    0;

/// Knopf für die Kopfzeile eines TeamSpeak-Raums: öffnet den TeamSpeak-Client
/// im Kanal. Zeigt nichts, wenn der Raum keinen Join-Link hat (also in allen
/// anderen Räumen). Aktualisiert sich, wenn die Bridge den Link ändert.
class TeamSpeakJoinButton extends StatelessWidget {
  final Room room;

  /// Öffnet den Link; für Tests austauschbar. Liefert false, wenn kein
  /// Programm den Link annimmt.
  final Future<bool> Function(Uri uri)? launcher;

  const TeamSpeakJoinButton({super.key, required this.room, this.launcher});

  @override
  Widget build(BuildContext context) => StreamBuilder<Object?>(
    stream: room.client.onRoomState.stream.where(
      (u) => u.roomId == room.id && u.state.type == teamspeakChannelStateType,
    ),
    builder: (context, _) {
      final uri = teamspeakJoinUri(room);
      if (uri == null) return const SizedBox.shrink();
      final label = _isChannel(room)
          ? 'Sprachkanal betreten'
          : 'TeamSpeak öffnen';
      return IconButton(
        icon: const Icon(Icons.headset_mic_outlined),
        tooltip: label,
        onPressed: () => _open(context, uri),
      );
    },
  );

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok =
          await (launcher ??
              (u) => launchUrl(u, mode: LaunchMode.externalApplication))(uri);
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'TeamSpeak ließ sich nicht öffnen. Ist der TeamSpeak-Client '
            'installiert?',
          ),
        ),
      );
    }
  }
}
