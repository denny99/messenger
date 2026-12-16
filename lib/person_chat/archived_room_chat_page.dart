import 'package:collection/collection.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'person_chat_page.dart';
import 'person_chats.dart';

/// Route `/rooms/archive/<id>`: ein verlassener Raum im Personen-Chat, nur
/// lesbar. Verlassene Räume stehen nicht in `client.rooms`; die Zeitleiste
/// kommt vom Archiv (`extra` der Route) oder wird hier aus dem Archiv
/// geladen (Link aus der Chatliste ohne `extra`).
class ArchivedRoomChatPage extends StatefulWidget {
  final String roomId;
  final Timeline? timeline;

  const ArchivedRoomChatPage({required this.roomId, this.timeline, super.key});

  @override
  State<ArchivedRoomChatPage> createState() => _ArchivedRoomChatPageState();
}

class _ArchivedRoomChatPageState extends State<ArchivedRoomChatPage> {
  late final Future<ArchivedRoom?> _archived = _load();

  Future<ArchivedRoom?> _load() async {
    final timeline = widget.timeline;
    if (timeline != null && timeline.room.id == widget.roomId) {
      return ArchivedRoom(room: timeline.room, timeline: timeline);
    }
    final archive = await Matrix.of(context).client.loadArchiveWithTimeline();
    return archive.firstWhereOrNull((a) => a.room.id == widget.roomId);
  }

  /// Messenger (Bewegung): Kreisel und Chat blenden ineinander über.
  @override
  Widget build(BuildContext context) => FutureBuilder<ArchivedRoom?>(
    future: _archived,
    builder: (context, snapshot) => MotionSwitcher(
      expand: true,
      scale: 1,
      duration: Motion.medium,
      child: KeyedSubtree(
        key: ValueKey(snapshot.data != null),
        child: _content(context, snapshot),
      ),
    ),
  );

  Widget _content(BuildContext context, AsyncSnapshot<ArchivedRoom?> snapshot) {
    final archived = snapshot.data;
    if (archived != null) {
      return PersonChatPage(
        personKey: roomChatKey(archived.room.id),
        roomId: archived.room.id,
        archived: archived,
      );
    }
    final done = snapshot.connectionState == ConnectionState.done;
    return Scaffold(
      appBar: AppBar(
        leading: FluffyThemes.isColumnMode(context)
            ? null
            : BackButton(onPressed: () => context.go('/rooms/archive')),
      ),
      body: Center(
        child: done
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  L10n.of(context).personChatArchivedGone,
                  textAlign: TextAlign.center,
                ),
              )
            : const CircularProgressIndicator.adaptive(),
      ),
    );
  }
}
