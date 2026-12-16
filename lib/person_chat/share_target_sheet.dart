import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/show_scaffold_dialog.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/empty_state.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/share_scaffold_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mime/mime.dart';

import 'person_chats.dart';
import 'start_choices.dart';

/// Messenger (Teilen): Wohin Geteiltes (aus einer anderen App) oder
/// Weitergeleitetes geht: Personen und Gruppen wie in der Chatliste, nicht
/// die einzelnen Räume der Bridges, dazwischen die Kontakte ohne Chat: eine
/// Liste nach Namen, darüber „Zuletzt“. Ein Tipp öffnet den Chat mit dem Geteilten in der Eingabe (Dateien in der
/// Anhangsleiste, Text im Feld); gesendet wird dort. Weitergeleitete
/// Nachrichten gehen ohne Rückfrage gleich in den Kanal, den die Zeile nennt
/// (PersonChatPage._applyShare): der Tipp auf „Weiterleiten an …“ ist die
/// Wahl. Bei jemandem ohne Chat öffnet sich sein Chatfenster wie bei „Neuer
/// Chat“; den Kanal wählt man dort, der Chat entsteht mit dem Senden.
/// Weiterleiten geht dorthin nur mit Textnachrichten ([forwardedText]): sie
/// landen als Text in der Eingabe; Bilder, Dateien und Orte brauchen einen
/// Raum, die Kontakte fehlen dann in der Auswahl.

/// Ein Ziel: ein Eintrag der Chatliste und der Raum, in den das Geteilte
/// geht.
class ShareTarget {
  final PersonChat chat;
  final Room room;

  const ShareTarget(this.chat, this.room);

  /// Wie beim Vorschlag im Teilen-Fenster von iOS (sharedConversationRoute):
  /// Die Umleitung von `/rooms/<id>` legt das Geteilte in [PendingShare] und
  /// öffnet den Personen-Chat auf diesem Kanal.
  String get route => Uri(
    path: '/rooms/${room.id}',
    queryParameters: {'client': room.client.clientName},
  ).toString();

  /// Das Netz des Kanals, null bei Matrix.
  ChatNetwork? get network {
    final network = chat.chatOf(room.id)?.network;
    return network == ChatNetwork.matrix ? null : network;
  }
}

/// Alle Personen und Gruppen mit einem Raum, in den man schreiben darf (ohne
/// die Chats mit den Bots der Bridges); die
/// neuesten zuerst, Chats ohne Nachricht am Ende. Eine Person bekommt ihren
/// Standard-Kanal ([defaultChannelRoom]), wie eine Nachricht von Siri.
List<ShareTarget> shareTargets(PersonChatIndex index) {
  final targets = <ShareTarget>[];
  for (final chat in index.byKey.values) {
    final rooms = chat.rooms
        .where(
          // Keine Steuer-Chats der Bridge-Bots (Steam, Signal bridge …).
          (r) =>
              r.canSendDefaultMessages &&
              !r.isSpace &&
              !isStickerRoom(r) &&
              !isBridgeBotChat(r),
        )
        .toList();
    if (rooms.isEmpty) continue;
    targets.add(
      ShareTarget(
        chat,
        rooms.length == 1
            ? rooms.single
            : defaultChannelRoom(rooms, rooms.first.client.userID),
      ),
    );
  }
  targets.sort((a, b) {
    final newer = b.chat.newestChat.room.latestEventReceivedTime.compareTo(
      a.chat.newestChat.room.latestEventReceivedTime,
    );
    return newer != 0 ? newer : a.chat.name.compareTo(b.chat.name);
  });
  return emptyChatsLast(targets, (t) => t.chat.hasNoMessages);
}

/// Suche: Name der Person oder eines ihrer Räume, dazu die Mail-Adressen
/// aus dem Adressbuch.
bool shareTargetMatches(PersonChat chat, String lowerCaseFilter) =>
    chat.matches(lowerCaseFilter) ||
    (chat.person?.entry?.emails.any(
          (e) => e.toLowerCase().contains(lowerCaseFilter),
        ) ??
        false);

/// Messenger (Teilen): jemand ohne Chat (aus dem Adressbuch oder ein
/// Steam-Freund), Schlüssel [newChatKey]. Ein Tipp öffnet sein Chatfenster
/// wie „Neuer Chat“.
class ShareContact {
  final String key;
  final ContactPerson person;

  const ShareContact(this.key, this.person);

  String get route => '/rooms/person/$key';

  /// Wo [PersonChatPage] das Geteilte abholt ([PendingShare]).
  String get pendingKey => personChatActiveId(key)!;

  /// Die Netze, in denen sich mit der Person ein Chat anlegen ließe (die
  /// bekannten Adressen); in der Zeile blass, weil es noch keinen gibt.
  List<ChatNetwork> get networks {
    final known = {for (final c in personStartChoices(person)) c.network};
    return ChatNetwork.values.where(known.contains).toList();
  }
}

/// Die Kontakte ohne Chat, nach Namen sortiert. Jede Person nur einmal:
/// wer unter demselben Namen schon als Chat in der Liste steht (oder
/// doppelt im Adressbuch), fehlt hier.
List<ShareContact> shareContacts(PersonChatIndex index) {
  final names = {
    for (final chat in index.byKey.values)
      if (!chat.isRoomOnly) contactNameKey(chat.name),
  }..remove('');
  final contacts = <ShareContact>[];
  for (final MapEntry(:key, value: person) in index.withoutChat.entries) {
    if (person.name.trim().isEmpty) continue;
    final name = contactNameKey(person.name);
    if (name.isNotEmpty && !names.add(name)) continue;
    contacts.add(ShareContact(key, person));
  }
  contacts.sort((a, b) => a.person.sortKey.compareTo(b.person.sortKey));
  return contacts;
}

/// Suche bei den Kontakten: Name, Nummer und Mail-Adressen.
bool shareContactMatches(ContactPerson person, String lowerCaseFilter) =>
    person.matches(lowerCaseFilter) ||
    (person.entry?.emails.any(
          (e) => e.toLowerCase().contains(lowerCaseFilter),
        ) ??
        false);

/// Der Text einer weitergeleiteten Textnachricht, sonst null (Bilder,
/// Dateien, Orte …). Für jemanden ohne Chat kommt er in die Eingabe.
String? forwardedText(ContentShareItem item) {
  final content = item.value;
  if (content['msgtype'] != MessageTypes.Text &&
      content['msgtype'] != MessageTypes.Notice) {
    return null;
  }
  final body = content['body'];
  return body is String && body.trim().isNotEmpty ? body : null;
}

/// Zeigt die Auswahl: am Telefon als Blatt über die ganze Höhe, im breiten
/// Fenster (Mac) als Karte in der Mitte. [index] nur für Tests, sonst der
/// des aktiven Kontos.
Future<void> showShareTargetSheet(
  BuildContext context,
  List<ShareItem> items, {
  ValueListenable<PersonChatIndex>? index,
}) {
  final sheet = ShareTargetSheet(items: items, index: index);
  if (FluffyThemes.isColumnMode(context)) {
    return showScaffoldDialog<void>(context: context, builder: (_) => sheet);
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    clipBehavior: Clip.hardEdge,
    builder: (_) => sheet,
  );
}

class ShareTargetSheet extends StatefulWidget {
  final List<ShareItem> items;
  final ValueListenable<PersonChatIndex>? index;

  const ShareTargetSheet({required this.items, this.index, super.key});

  @override
  State<ShareTargetSheet> createState() => _ShareTargetSheetState();
}

class _ShareTargetSheetState extends State<ShareTargetSheet> {
  /// So viele der neuesten Chats stehen oben in der Reihe; die Reihe gibt es
  /// erst, wenn die Liste länger ist.
  static const _recentCount = 8;

  final _filter = TextEditingController();

  /// Schlüssel des eben gewählten Chats; danach zählt kein Tipp mehr.
  String? _picked;

  bool get _forwarding => widget.items.any((i) => i is ContentShareItem);

  /// Kontakte ohne Chat nur, wenn alles ohne Raum in die Eingabe passt:
  /// Weitergeleitetes nur als Text ([forwardedText]).
  bool get _contactsAllowed => widget.items.every(
    (i) => i is! ContentShareItem || forwardedText(i) != null,
  );

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _pick(ShareTarget target) async {
    if (_picked != null) return;
    setState(() => _picked = target.chat.key);
    // Die Auswahl kurz zeigen, dann in den Chat.
    await Future<void>.delayed(Motion.of(context, Motion.medium));
    if (!mounted) return;
    final router = GoRouter.of(context);
    // Wie ShareScaffoldDialog: das Blatt und was darunter offen ist (etwa
    // die Bildansicht) schließen, dann in den Chat.
    while (router.canPop()) {
      router.pop();
    }
    router.go(target.route, extra: widget.items);
  }

  /// Jemand ohne Chat: sein Chatfenster wie bei „Neuer Chat“, das Geteilte
  /// holt es aus [PendingShare].
  Future<void> _pickContact(ShareContact contact) async {
    if (_picked != null) return;
    setState(() => _picked = contact.key);
    await Future<void>.delayed(Motion.of(context, Motion.medium));
    if (!mounted) return;
    final router = GoRouter.of(context);
    while (router.canPop()) {
      router.pop();
    }
    PendingShare.put(contact.pendingKey, widget.items);
    router.go(contact.route, extra: contact.person);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final index =
        widget.index ?? PersonChats.of(Matrix.of(context).client).index;
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: CloseButton(onPressed: () => Navigator.of(context).pop()),
        ),
        title: Text(
          _forwarding ? l10n.forwardTargetTitle : l10n.shareTargetTitle,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                filled: true,
                fillColor: theme.colorScheme.secondaryContainer,
                border: OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.circular(99),
                ),
                contentPadding: EdgeInsets.zero,
                hintText: l10n.shareTargetSearchHint,
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.normal,
                ),
                prefixIcon: Icon(
                  Icons.search_outlined,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                suffixIcon: MotionPop(
                  visible: _filter.text.isNotEmpty,
                  child: IconButton(
                    tooltip: l10n.clear,
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_filter.clear),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: ValueListenableBuilder<PersonChatIndex>(
        valueListenable: index,
        builder: (context, index, _) => _buildList(context, index),
      ),
    );
  }

  Widget _buildList(BuildContext context, PersonChatIndex index) {
    final l10n = L10n.of(context);
    final filter = _filter.text.trim().toLowerCase();
    final all = shareTargets(index);
    final shown = filter.isEmpty
        ? all
        : all.where((t) => shareTargetMatches(t.chat, filter)).toList();
    final recent = filter.isEmpty && all.length > _recentCount
        ? all.take(_recentCount).toList()
        : const <ShareTarget>[];
    final contacts = _contactsAllowed
        ? shareContacts(index)
        : const <ShareContact>[];
    final shownContacts = filter.isEmpty
        ? contacts
        : contacts.where((c) => shareContactMatches(c.person, filter)).toList();
    // Eine Liste nach Namen: Chats und Leute ohne Chat gemischt; wer zuletzt
    // geschrieben hat, steht oben unter „Zuletzt“.
    final rows = <Object>[...shown, ...shownContacts]
      ..sort((a, b) => _rowSortKey(a).compareTo(_rowSortKey(b)));
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: ShareItemsPreview(items: widget.items),
          ),
        ),
        if (recent.isNotEmpty) ...[
          SliverToBoxAdapter(child: _SectionTitle(l10n.shareTargetRecent)),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: recent.length,
                itemBuilder: (context, i) => _RecentTarget(
                  recent[i],
                  picked: _picked == recent[i].chat.key,
                  onTap: () => _pick(recent[i]),
                ),
              ),
            ),
          ),
        ],
        if (shown.isEmpty && shownContacts.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: !index.ready && all.isEmpty
                ? const Center(child: CircularProgressIndicator.adaptive())
                : EmptyState(
                    kind: filter.isEmpty
                        ? EmptyStateKind.empty
                        : EmptyStateKind.noResults,
                    text: filter.isEmpty
                        ? l10n.emptyStateNoChats
                        : l10n.emptyStateNothingFound,
                  ),
          )
        else ...[
          if (recent.isNotEmpty)
            SliverToBoxAdapter(child: _SectionTitle(l10n.shareTargetAllChats)),
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => switch (rows[i]) {
              final ShareTarget target => _ShareTargetTile(
                target,
                picked: _picked == target.chat.key,
                onTap: () => _pick(target),
              ),
              final contact as ShareContact => _ShareContactTile(
                contact,
                picked: _picked == contact.key,
                onTap: () => _pickContact(contact),
              ),
            },
          ),
        ],
        SliverPadding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + 16,
          ),
        ),
      ],
    );
  }
}

/// Sortiert Chats und Kontakte ohne Chat gemeinsam nach Namen.
String _rowSortKey(Object row) => switch (row) {
  final ShareTarget target => contactSortKey(target.chat.name),
  final contact as ShareContact => contact.person.sortKey,
};

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// Bild einer Person oder Gruppe.
Widget _avatarOf(ShareTarget target, {double size = Avatar.defaultSize}) {
  final person = target.chat.person;
  return person == null
      ? Avatar(
          mxContent: target.room.avatar,
          name: target.chat.name,
          size: size,
          client: target.room.client,
        )
      : PersonAvatar(person, size: size);
}

/// Zeile der Liste: Bild, Name, Kanal (bei Gruppen die Teilnehmer) und die
/// Logos der Netze wie in der Chatliste.
class _ShareTargetTile extends StatelessWidget {
  final ShareTarget target;
  final bool picked;
  final void Function() onTap;

  const _ShareTargetTile(
    this.target, {
    required this.picked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final chat = target.chat;
    final room = target.room;
    final network = chat.chatOf(room.id)?.network ?? ChatNetwork.matrix;
    final subtitle = chat.isRoomOnly
        ? l10n.countParticipants(
            (room.summary.mJoinedMemberCount ?? 0) +
                (room.summary.mInvitedMemberCount ?? 0),
          )
        : l10n.shareTargetVia(network.displayName(l10n));
    return _PickTile(
      picked: picked,
      onTap: onTap,
      leading: _avatarOf(target),
      title: chat.name,
      subtitle: subtitle,
      logos: (ring) => NetworkLogoStack(
        networks: chat.networks,
        faded: chat.pendingNetworks,
        ringColor: ring,
      ),
    );
  }
}

/// Zeile eines Kontakts ohne Chat: Bild und Name, rechts blass die Netze,
/// in denen sich ein Chat anlegen ließe; keine Adressen oder Matrix-IDs.
class _ShareContactTile extends StatelessWidget {
  final ShareContact contact;
  final bool picked;
  final void Function() onTap;

  const _ShareContactTile(
    this.contact, {
    required this.picked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => _PickTile(
    picked: picked,
    onTap: onTap,
    leading: PersonAvatar(contact.person),
    title: contact.person.name,
    logos: (ring) => NetworkLogoStack(
      networks: const [],
      faded: contact.networks,
      ringColor: ring,
    ),
  );
}

/// Gemeinsame Form der Zeilen. Gewählt blendet die Zeile über und ein Haken
/// klappt auf; [logos] bekommt die Farbe für die Ringe um die Logos.
class _PickTile extends StatelessWidget {
  final bool picked;
  final void Function() onTap;
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget Function(Color ring) logos;

  const _PickTile({
    required this.picked,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.logos,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = theme.colorScheme.secondaryContainer;
    final subtitle = this.subtitle;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: picked ? selected : selected.withAlpha(0)),
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        builder: (context, color, child) => Material(
          borderRadius: BorderRadius.circular(AppConfig.borderRadius),
          clipBehavior: Clip.hardEdge,
          color: color,
          child: child,
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          // Zeilen ohne Untertitel (Kontakte) so hoch wie die mit.
          minTileHeight: 72,
          onTap: onTap,
          leading: leading,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: subtitle == null
              ? null
              : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              logos(picked ? selected : theme.scaffoldBackgroundColor),
              MotionReveal(
                axis: Axis.horizontal,
                alignment: Alignment.centerLeft,
                child: picked
                    ? Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.check_circle,
                          color: theme.colorScheme.primary,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ein Chat in der Reihe der neuesten oben: großes Bild mit dem Netz des
/// Kanals, darunter der Vorname. Gewählt bekommt das Bild einen Ring.
class _RecentTarget extends StatelessWidget {
  final ShareTarget target;
  final bool picked;
  final void Function() onTap;

  const _RecentTarget(this.target, {required this.picked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chat = target.chat;
    final name = chat.isRoomOnly ? chat.name : chat.name.split(' ').first;
    return SizedBox(
      width: 76,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConfig.borderRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              PressScale(
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.curve,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: picked
                          ? theme.colorScheme.primary
                          : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: WithNetworkBadge(
                    network: target.network,
                    borderColor: theme.scaffoldBackgroundColor,
                    child: _avatarOf(target, size: 52),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _isImage(XFile file) =>
    (file.mimeType ?? lookupMimeType(file.path) ?? '').startsWith('image/');

/// Was geteilt wird, oben in der Auswahl: bis zu drei Kacheln (Bilder als
/// Vorschau, sonst ein Symbol), dazu die Anzahl und Dateinamen oder der
/// Anfang des Texts.
class ShareItemsPreview extends StatelessWidget {
  final List<ShareItem> items;

  const ShareItemsPreview({required this.items, super.key});

  static const _maxTiles = 3;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final files = [for (final i in items.whereType<FileShareItem>()) i.value];
    final texts = [
      for (final i in items.whereType<TextShareItem>())
        if (i.value.trim().isNotEmpty) i.value.trim(),
    ];
    final messages = [
      for (final i in items.whereType<ContentShareItem>()) i.value,
    ];
    final images = files.where(_isImage).toList();
    final title = [
      if (files.isNotEmpty)
        images.length == files.length
            ? l10n.sharePhotoCount(files.length)
            : l10n.shareFileCount(files.length),
      if (messages.isNotEmpty) l10n.shareMessageCount(messages.length),
      if (texts.isNotEmpty && files.isEmpty && messages.isEmpty)
        l10n.shareTargetText,
    ].join(' · ');
    final detail = [
      ...texts,
      for (final f in files)
        if (!_isImage(f)) f.name,
      for (final m in messages)
        if (m['body'] case final String body when body.trim().isNotEmpty)
          body.trim(),
    ].join('\n');
    final tiles = <Widget>[
      for (final f in images) _ImageTile(f),
      for (final f in files)
        if (!_isImage(f)) const _IconTile(Icons.insert_drive_file_outlined),
      for (final m in messages) _IconTile(_messageIcon(m)),
      for (final t in texts)
        _IconTile(
          Uri.tryParse(t)?.hasScheme ?? false
              ? Icons.link
              : Icons.notes_outlined,
        ),
    ];
    final hidden = tiles.length - _maxTiles;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppConfig.borderRadius),
      ),
      child: Row(
        children: [
          for (final (i, tile) in tiles.take(_maxTiles).indexed)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: i == _maxTiles - 1 && hidden > 0
                  ? _MoreTile(count: hidden + 1, child: tile)
                  : tile,
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty)
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _messageIcon(Map<String, Object?> content) =>
      switch (content['msgtype']) {
        MessageTypes.Image => Icons.image_outlined,
        MessageTypes.Video => Icons.videocam_outlined,
        MessageTypes.Audio => Icons.mic_none_outlined,
        MessageTypes.File => Icons.insert_drive_file_outlined,
        MessageTypes.Location => Icons.location_on_outlined,
        _ => Icons.chat_bubble_outline,
      };
}

const _tileSize = 52.0;

class _IconTile extends StatelessWidget {
  final IconData icon;

  const _IconTile(this.icon);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: _tileSize,
      height: _tileSize,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
      ),
      child: Icon(icon, color: theme.colorScheme.onSecondaryContainer),
    );
  }
}

class _ImageTile extends StatelessWidget {
  final XFile file;

  const _ImageTile(this.file);

  @override
  Widget build(BuildContext context) {
    const fallback = _IconTile(Icons.image_outlined);
    if (kIsWeb) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
      child: Image.file(
        File(file.path),
        width: _tileSize,
        height: _tileSize,
        fit: BoxFit.cover,
        cacheWidth: (_tileSize * 3).round(),
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

/// Die letzte Kachel mit „+n“ für alles, was keinen Platz mehr hat.
class _MoreTile extends StatelessWidget {
  final int count;
  final Widget child;

  const _MoreTile({required this.count, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        child,
        Container(
          width: _tileSize,
          height: _tileSize,
          decoration: BoxDecoration(
            color: colors.mediaBackground.withAlpha(140),
            borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
          ),
          alignment: Alignment.center,
          child: Text(
            '+$count',
            style: theme.textTheme.titleMedium?.copyWith(color: colors.onMedia),
          ),
        ),
      ],
    );
  }
}
