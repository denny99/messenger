import 'package:fluffychat/utils/recent_stickers_store.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'add_sticker_button.dart';

/// Messenger (Sticker): der Sticker-Tab des Personen-Chats, aufgebaut wie
/// bei WhatsApp. Oben Suche und „Verwalten“; darunter Abschnitte (Zuletzt,
/// Meine Sticker mit „Sticker erstellen“ vorne, je ein Paket), lange
/// Abschnitte auf zwei Reihen zugeklappt mit „+N“; unten eine Leiste mit
/// einem Symbol je Abschnitt, die dorthin springt.
class StickerPanel extends StatefulWidget {
  const StickerPanel({required this.room, required this.onSelected, super.key});

  /// Raum, dessen Pakete gelten (Raum-Pakete, persönliche, emote_rooms).
  final Room room;

  final void Function(ImagePackImageContent sticker) onSelected;

  @override
  State<StickerPanel> createState() => _StickerPanelState();
}

/// Was ein zugeklappter Abschnitt zeigt: höchstens [rows] Reihen zu
/// [columns], davon [leading] Felder für Knöpfe davor („Sticker erstellen“)
/// und, wenn nicht alles passt, das letzte Feld für „+N“ mit [hidden].
({List<T> shown, int hidden}) collapseStickers<T>(
  List<T> items, {
  required int columns,
  int rows = 2,
  int leading = 0,
}) {
  final room = columns * rows - leading;
  if (items.length <= room) return (shown: items, hidden: 0);
  final shown = items.take(room - 1).toList();
  return (shown: shown, hidden: items.length - shown.length);
}

/// Sticker, deren Kurzname oder Beschreibung [query] enthält, jeder nur
/// einmal (gleiche Datei in mehreren Paketen).
List<MapEntry<String, ImagePackImageContent>> searchStickers(
  Iterable<ImagePackContent> packs,
  String query,
) {
  final q = query.trim().toLowerCase();
  final seen = <String>{};
  return [
    for (final pack in packs)
      for (final entry in pack.images.entries)
        if ((entry.key.toLowerCase().contains(q) ||
                (entry.value.body?.toLowerCase().contains(q) ?? false)) &&
            seen.add(entry.value.url.toString()))
          entry,
  ];
}

/// Reihenfolge der mitgelieferten Pakete (Wunsch von Denny, 16.12.2026):
/// deltastone, Poolmeier, Gaming (die Hunde), Claude, Katzen; dann Pakete,
/// die hier nicht stehen; zuletzt die beiden Emoji-Pakete.
const _packsFirst = ['deltastone', 'poolmeier', 'gaming', 'claude', 'cats'];
const _packsLast = ['fluent', 'noto'];

/// Rang eines Pakets nach seinem Slug. Pakete aus Sticker-Räumen heißen
/// beim SDK `<raumname>-<paket-id>-<raum-id>` (slugify), daher zählt die
/// Paket-ID als ein Stück zwischen Bindestrichen.
int stickerPackRank(String slug) {
  final parts = slug.toLowerCase().split('-').toSet();
  for (final (i, id) in _packsFirst.indexed) {
    if (parts.contains(id)) return i;
  }
  for (final (i, id) in _packsLast.indexed) {
    if (parts.contains(id)) return _packsFirst.length + 1 + i;
  }
  return _packsFirst.length;
}

/// [slugs] nach [stickerPackRank], bei gleichem Rang in der alten Folge.
List<String> sortStickerPacks(Iterable<String> slugs) {
  final indexed = slugs.indexed.toList();
  indexed.sort((a, b) {
    final byRank = stickerPackRank(a.$2).compareTo(stickerPackRank(b.$2));
    return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
  });
  return [for (final (_, slug) in indexed) slug];
}

class _Section {
  _Section({
    required this.id,
    required this.title,
    required this.entries,
    this.iconUri,
    this.iconData,
    this.canCreate = false,
    this.collapsible = true,
  });

  final String id;
  final String title;
  final List<MapEntry<String, ImagePackImageContent>> entries;
  final Uri? iconUri;
  final IconData? iconData;

  /// „Sticker erstellen“ als erstes Feld (Meine Sticker).
  final bool canCreate;

  /// Zuletzt benutzt wird nur gekürzt, nicht aufklappbar.
  final bool collapsible;
}

class _StickerPanelState extends State<StickerPanel> {
  final _searchController = TextEditingController();
  final _expanded = <String>{};
  String _query = '';
  String? _current;

  /// Am iPhone (rund 375 breit) fünf Sticker je Reihe, wie bei WhatsApp.
  static const _tileExtent = 68.0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _select(MapEntry<String, ImagePackImageContent> entry) {
    final copy = ImagePackImageContent.fromJson(entry.value.toJson().copy());
    copy.body ??= entry.key;
    widget.onSelected(copy);
  }

  List<_Section> _sections(Map<String, ImagePackContent> packs) {
    final byUrl = <String, MapEntry<String, ImagePackImageContent>>{};
    for (final pack in packs.values) {
      for (final entry in pack.images.entries) {
        byUrl.putIfAbsent(entry.value.url.toString(), () => entry);
      }
    }
    final recent =
        RecentStickersStore.read(
              Matrix.of(context).store,
              widget.room.client.userID,
            )
            .map((url) => byUrl[url])
            .whereType<MapEntry<String, ImagePackImageContent>>();
    final mine = packs['user'];
    return [
      if (recent.isNotEmpty)
        _Section(
          id: 'recent',
          title: 'Zuletzt',
          entries: recent.toList(),
          iconData: Icons.schedule,
          collapsible: false,
        ),
      _Section(
        id: 'user',
        title: 'Meine Sticker',
        entries: mine?.images.entries.toList() ?? const [],
        iconData: Icons.face_outlined,
        canCreate: true,
      ),
      for (final slug in sortStickerPacks(packs.keys))
        if (packs[slug] case final pack?
            when slug != 'user' && pack.images.isNotEmpty)
          _Section(
            id: slug,
            title: pack.pack.displayName ?? slug,
            entries: pack.images.entries.toList(),
            iconUri: pack.pack.avatarUrl ?? pack.images.values.first.url,
          ),
    ];
  }

  /// Schlüssel je Abschnitt, über Neuaufbauten hinweg gleich: die
  /// Abschnitte entstehen bei jedem Aufbau neu, der Sprung aus der Leiste
  /// läuft aber erst nach dem Aufbau, der den Abschnitt aufklappt.
  final _sectionKeys = <String, GlobalKey>{};

  GlobalKey _keyOf(_Section section) =>
      _sectionKeys.putIfAbsent(section.id, GlobalKey.new);

  /// Springt zu [section] und klappt sie auf: wer ein Paket wählt, will es
  /// ganz sehen.
  void _jumpTo(_Section section) {
    setState(() {
      _current = section.id;
      _expanded.add(section.id);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _keyOf(section).currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final packs = widget.room.getImagePacks(ImagePackUsage.sticker);
    final sections = _sections(packs);
    final searching = _query.trim().isNotEmpty;

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      // Kein SafeArea: das Panel schwebt über der Eingabe, der Rand zum
      // unteren Bildschirmende gehört der Eingabe.
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (text) => setState(() => _query = text),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderSide: BorderSide.none,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      contentPadding: EdgeInsets.zero,
                      hintText: 'Suchen',
                      prefixIcon: const Icon(Icons.search_outlined),
                      suffixIcon: searching
                          ? IconButton(
                              icon: const Icon(Icons.close),
                              tooltip: 'Suche leeren',
                              onPressed: () => setState(() {
                                _searchController.clear();
                                _query = '';
                              }),
                            )
                          : null,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push('/rooms/settings/chat/emotes'),
                  child: const Text('Verwalten'),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = (constraints.maxWidth / _tileExtent)
                    .floor()
                    .clamp(3, 10);
                return searching
                    ? _searchResults(packs, columns)
                    : _sectionList(sections, columns);
              },
            ),
          ),
          if (!searching) _navigationBar(theme, sections),
        ],
      ),
    );
  }

  Widget _searchResults(Map<String, ImagePackContent> packs, int columns) {
    final found = searchStickers(packs.values, _query);
    if (found.isEmpty) {
      return const Center(child: Text('Keine Sticker gefunden'));
    }
    return GridView.count(
      crossAxisCount: columns,
      padding: const EdgeInsets.all(8),
      children: [for (final entry in found) _stickerTile(entry)],
    );
  }

  Widget _sectionList(List<_Section> sections, int columns) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final section in sections) _section(section, columns)],
      ),
    );
  }

  Widget _section(_Section section, int columns) {
    final theme = Theme.of(context);
    final leading = section.canCreate ? 1 : 0;
    final expanded = _expanded.contains(section.id);
    final collapsed = expanded
        ? (shown: section.entries, hidden: 0)
        : collapseStickers(section.entries, columns: columns, leading: leading);
    final tiles = [
      if (section.canCreate) _createTile(),
      for (final entry in collapsed.shown) _stickerTile(entry),
      if (collapsed.hidden > 0 && section.collapsible)
        _moreTile(section, collapsed.hidden),
    ];
    return Column(
      key: _keyOf(section),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Text(
            section.title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: tiles,
        ),
      ],
    );
  }

  Widget _stickerTile(MapEntry<String, ImagePackImageContent> entry) {
    return Tooltip(
      message: entry.value.body ?? entry.key,
      child: InkWell(
        key: ValueKey('sticker_${entry.value.url}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _select(entry),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: MxcImage(
            uri: entry.value.url,
            fit: BoxFit.contain,
            width: 128,
            height: 128,
            animated: true,
            isThumbnail: false,
          ),
        ),
      ),
    );
  }

  Widget _createTile() {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(4),
      // Material statt Ink: Ink malt auf das Material des ganzen Panels und
      // schaut dann über der Liste heraus, wenn das Feld weggescrollt ist.
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: AddStickerButton(
          client: widget.room.client,
          onAdded: () => setState(() {}),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add_box, color: theme.colorScheme.primary),
              const SizedBox(height: 4),
              Text(
                'Sticker erstellen',
                textAlign: TextAlign.center,
                maxLines: 2,
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreTile(_Section section, int hidden) {
    final theme = Theme.of(context);
    return Center(
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => setState(() => _expanded.add(section.id)),
          child: SizedBox.square(
            dimension: 56,
            child: Center(
              child: Text('+$hidden', style: theme.textTheme.titleMedium),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navigationBar(ThemeData theme, List<_Section> sections) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final section in sections)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 6,
                    ),
                    child: Tooltip(
                      message: section.title,
                      child: Material(
                        color: _current == section.id
                            ? theme.colorScheme.surfaceContainerHighest
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _jumpTo(section),
                          child: SizedBox(
                            width: 44,
                            child: Center(
                              child: section.iconUri == null
                                  ? Icon(section.iconData)
                                  : MxcImage(
                                      uri: section.iconUri,
                                      width: 30,
                                      height: 30,
                                      fit: BoxFit.contain,
                                      isThumbnail: false,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          AddStickerButton(
            client: widget.room.client,
            onAdded: () => setState(() {}),
          ),
        ],
      ),
    );
  }
}
