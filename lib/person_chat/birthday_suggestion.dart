// Messenger (Geburtstag): Hat die Person heute Geburtstag (Adressbuch) und
// man hat ihr heute noch nichts geschrieben, steht über der Eingabe ein
// kleiner Vorschlag „Alles Gute wünschen“ mit dem Geburtstags-Sticker aus den
// mitgelieferten Paketen. Ein Tipp schickt den Sticker (wie aus dem
// Sticker-Fenster) und spielt den Geburtstags-Effekt; das Kreuz blendet den
// Vorschlag für diese Person bis morgen aus.

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/composer_actions.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pakete, deren Geburtstags-Sticker vorgeschlagen wird, der erste
/// vorhandene gewinnt (`assets/stickers/<paket>/pack.json`).
const _birthdayPacks = ['cats', 'claude', 'poolmeier', 'deltastone'];

/// Schlüssel des Geburtstags-Stickers in den Paketen.
const _birthdayKey = 'geburtstag';

/// Der Geburtstags-Sticker aus den mitgelieferten Paketen, die [room] kennt,
/// oder `null`, solange sie noch nicht hochgeladen sind.
ImagePackImageContent? birthdaySticker(Room room) {
  final packs = room.getImagePacks(ImagePackUsage.sticker);
  for (final id in _birthdayPacks) {
    for (final MapEntry(key: slug, value: pack) in packs.entries) {
      // Pakete aus Sticker-Räumen heißen `<raum>-<paket-id>-<raum-id>`.
      if (!slug.toLowerCase().split('-').contains(id)) continue;
      final sticker = pack.images[_birthdayKey];
      if (sticker == null) continue;
      final copy = ImagePackImageContent.fromJson(sticker.toJson().copy());
      copy.body ??= _birthdayKey;
      return copy;
    }
  }
  return null;
}

String _day(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Ob der Vorschlag für [personKey] heute ([now]) ausgeblendet ist.
bool birthdaySuggestionDismissed(
  SharedPreferences store,
  String personKey,
  DateTime now,
) =>
    (store.getStringList(AppSettings.birthdaySuggestionDismissed.key) ??
            const <String>[])
        .contains('${_day(now)}|$personKey');

/// Blendet den Vorschlag für [personKey] bis zum Ende von [now] aus; ältere
/// Einträge fallen dabei weg.
Future<void> dismissBirthdaySuggestion(
  SharedPreferences store,
  String personKey,
  DateTime now,
) async {
  final key = AppSettings.birthdaySuggestionDismissed.key;
  final today = '${_day(now)}|';
  final kept = [
    for (final entry in store.getStringList(key) ?? const <String>[])
      if (entry.startsWith(today)) entry,
  ];
  if (!kept.contains('$today$personKey')) kept.add('$today$personKey');
  await store.setStringList(key, kept);
}

/// Ob [me] in [events] (neueste zuerst) heute ([now]) schon etwas
/// geschrieben hat: Nachricht oder Sticker.
bool wroteToday(Iterable<Event> events, String? me, DateTime now) {
  if (me == null) return false;
  final start = DateTime(now.year, now.month, now.day);
  for (final event in events) {
    final at = event.originServerTs.toLocal();
    if (at.isBefore(start)) return false;
    if (event.senderId == me &&
        (event.type == EventTypes.Message ||
            event.type == EventTypes.Sticker)) {
      return true;
    }
  }
  return false;
}

/// Der Vorschlag über der Eingabe; klappt mit [MotionReveal] auf und zu.
class BirthdaySuggestion extends StatefulWidget {
  final ContactPerson? person;

  /// Schlüssel der Person (für „heute ausgeblendet“).
  final String personKey;

  /// Der gewählte Kanal, `null`, wenn dort keine Sticker gehen (Mail).
  final Room? room;

  /// Die Nachrichten des Chats, neueste zuerst.
  final Iterable<Event> events;
  final SharedPreferences store;

  /// Schickt den Sticker in [room].
  final void Function(Room room, ImagePackImageContent sticker) onSend;

  /// Sucht den Sticker (Tests ersetzen das).
  final ImagePackImageContent? Function(Room room) stickerOf;

  /// Zeigt den Sticker (Tests ersetzen das).
  final Widget Function(ImagePackImageContent sticker)? preview;

  /// Jetzt (Tests setzen eine feste Zeit).
  final DateTime? now;

  const BirthdaySuggestion({
    required this.person,
    required this.personKey,
    required this.room,
    required this.events,
    required this.store,
    required this.onSend,
    this.stickerOf = birthdaySticker,
    this.preview,
    this.now,
    super.key,
  });

  @override
  State<BirthdaySuggestion> createState() => _BirthdaySuggestionState();
}

class _BirthdaySuggestionState extends State<BirthdaySuggestion> {
  /// Nach einem Tipp sofort weg, auch bevor das Echo im Verlauf steht.
  bool _sent = false;

  ImagePackImageContent? _sticker(BuildContext context, DateTime now) {
    final room = widget.room;
    final person = widget.person;
    if (_sent || room == null || person == null) return null;
    if (!person.hasBirthdayToday(now)) return null;
    if (birthdaySuggestionDismissed(widget.store, widget.personKey, now)) {
      return null;
    }
    if (composerBlockedReason(context, room) != null) return null;
    if (wroteToday(widget.events, room.client.userID, now)) return null;
    return widget.stickerOf(room);
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final sticker = _sticker(context, now);
    return MotionReveal(
      alignment: Alignment.bottomCenter,
      child: sticker == null ? null : _chip(context, sticker, now),
    );
  }

  Widget _chip(
    BuildContext context,
    ImagePackImageContent sticker,
    DateTime now,
  ) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final color = theme.colorScheme.onTertiaryContainer;
    final radius = BorderRadius.circular(AppConfig.borderRadius);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: FluffyThemes.maxTimelineWidth,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: theme.colorScheme.tertiaryContainer,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                onTap: () {
                  final room = widget.room;
                  if (room == null) return;
                  setState(() => _sent = true);
                  widget.onSend(room, sticker);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 2, 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 40,
                        child:
                            widget.preview?.call(sticker) ??
                            MxcImage(
                              uri: sticker.url,
                              width: 40,
                              height: 40,
                              fit: BoxFit.contain,
                              animated: true,
                              isThumbnail: false,
                            ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.cake_outlined, size: 18, color: color),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.birthdaySuggestion,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        color: color,
                        visualDensity: VisualDensity.compact,
                        tooltip: l10n.birthdaySuggestionDismiss,
                        onPressed: () async {
                          await dismissBirthdaySuggestion(
                            widget.store,
                            widget.personKey,
                            now,
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
