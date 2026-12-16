import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/recent_stickers_store.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:fluffychat/widgets/panel_chrome.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'add_sticker_button.dart';

/// Messenger (Sticker): der Sticker-Tab des Personen-Chats, aufgebaut wie
/// bei WhatsApp. Oben Suche und „Verwalten“; darunter Abschnitte (Zuletzt,
/// Meine Sticker mit „Sticker erstellen“ vorne, je ein Paket), lange
/// Abschnitte auf zwei Reihen zugeklappt mit „+N“; unten eine Leiste mit
/// einem Symbol je Abschnitt, die dorthin springt. Am Desktop steht der
/// Cursor gleich in der Suche; ↑/↓/←/→ wählen einen Sticker, Enter schickt
/// ihn (bei einer Suche ohne Wahl den ersten Treffer).
class StickerPanel extends StatefulWidget {
  const StickerPanel({
    required this.room,
    required this.onSelected,
    this.autofocus = false,
    super.key,
  });

  /// Suche beim Öffnen fokussieren (Desktop: Tippen sucht, Pfeiltasten
  /// wählen).
  final bool autofocus;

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
  final _searchFocus = FocusNode();
  final _expanded = <String>{};
  String _query = '';
  String? _current;

  /// Messenger (Sticker): das mit den Pfeiltasten markierte Feld als
  /// „`abschnitt#stelle`“; null: keins, die Tasten gehören der Suche.
  String? _cursor;

  /// Raster des letzten Aufbaus, je Reihe die Felder; null für eins, das
  /// die Tastatur überspringt („Sticker erstellen“).
  final _grid = <List<String?>>[];
  final _cellActions = <String, VoidCallback>{};
  final _cellKeys = <String, GlobalKey>{};

  /// Am iPhone (rund 375 breit) fünf Sticker je Reihe, wie bei WhatsApp.
  static const _tileExtent = 68.0;

  @override
  void initState() {
    super.initState();
    // Auch das X im Suchfeld (leert ohne onChanged) soll neu aufbauen.
    _searchController.addListener(_onSearch);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _onSearch() {
    if (_searchController.text == _query) return;
    setState(() {
      _query = _searchController.text;
      _cursor = null;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  (int, int)? _positionOf(String? id) {
    if (id == null) return null;
    for (final (r, row) in _grid.indexed) {
      final c = row.indexOf(id);
      if (c != -1) return (r, c);
    }
    return null;
  }

  /// Pfeiltasten und Enter, solange der Fokus im Fenster liegt (in der
  /// Suche). ↑/↓ gehen nie an den Chat dahinter (dort wählen sie eine
  /// Nachricht zum Antworten).
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is! KeyDownEvent) return KeyEventResult.handled;
      final id =
          _cursor ??
          (_query.trim().isEmpty
              ? null
              : _grid.expand((row) => row).whereType<String>().firstOrNull);
      final action = _cellActions[id];
      if (action == null) return KeyEventResult.ignored;
      action();
      return KeyEventResult.handled;
    }
    final (dx, dy) = switch (key) {
      LogicalKeyboardKey.arrowDown => (0, 1),
      LogicalKeyboardKey.arrowUp => (0, -1),
      // ←/→ bewegen den Textcursor, bis ein Sticker markiert ist.
      LogicalKeyboardKey.arrowRight when _cursor != null => (1, 0),
      LogicalKeyboardKey.arrowLeft when _cursor != null => (-1, 0),
      _ => (0, 0),
    };
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    final to = stepGridCursor(
      [
        for (final row in _grid) [for (final id in row) id != null],
      ],
      _positionOf(_cursor),
      dx: dx,
      dy: dy,
    );
    final id = to == null ? null : _grid[to.$1][to.$2];
    setState(() {
      _cursor = id;
      if (id != null && _query.trim().isEmpty) {
        _current = id.substring(0, id.lastIndexOf('#'));
      }
    });
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _cellKeys[id]?.currentContext;
        if (context == null) return;
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 120),
          alignmentPolicy: dx > 0 || dy > 0
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      });
    }
    return KeyEventResult.handled;
  }

  /// Ein Feld, das die Tastatur ansteuern kann: markiert mit heller Fläche.
  /// Messenger (Bewegung): die Markierung blendet über; der Baum bleibt
  /// gleich (nur die Farbe wechselt), sonst lädt das Bild neu.
  Widget _cell(String id, VoidCallback activate, Widget child) {
    _cellActions[id] = activate;
    final mark = Theme.of(context).colorScheme.secondaryContainer;
    return KeyedSubtree(
      key: _cellKeys.putIfAbsent(id, GlobalKey.new),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        decoration: BoxDecoration(
          color: _cursor == id ? mark : mark.withAlpha(0),
          borderRadius: BorderRadius.circular(12),
        ),
        child: PressScale(hoverScale: 1.06, child: child),
      ),
    );
  }

  void _addRows(List<String?> ids, int columns) {
    for (var i = 0; i < ids.length; i += columns) {
      _grid.add(ids.skip(i).take(columns).toList());
    }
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
    final l10n = L10n.of(context);
    return [
      if (recent.isNotEmpty)
        _Section(
          id: 'recent',
          title: l10n.stickerRecent,
          entries: recent.toList(),
          iconData: Icons.schedule,
          collapsible: false,
        ),
      _Section(
        id: 'user',
        title: l10n.stickerMine,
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
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: PanelSearchField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        context.push('/rooms/settings/chat/emotes'),
                    child: Text(L10n.of(context).stickerManage),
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
                  _grid.clear();
                  _cellActions.clear();
                  // Messenger (Bewegung): Suche und Abschnitte blenden über.
                  return MotionSwitcher(
                    expand: true,
                    scale: 1,
                    child: KeyedSubtree(
                      key: ValueKey(searching),
                      child: searching
                          ? _searchResults(packs, columns)
                          : _sectionList(sections, columns),
                    ),
                  );
                },
              ),
            ),
            // Messenger (Bewegung): die Leiste klappt beim Suchen weg.
            MotionReveal(
              alignment: Alignment.bottomCenter,
              child: searching ? null : _navigationBar(theme, sections),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchResults(Map<String, ImagePackContent> packs, int columns) {
    final found = searchStickers(packs.values, _query);
    if (found.isEmpty) {
      return Center(child: Text(L10n.of(context).stickerNoneFound));
    }
    final ids = [for (var i = 0; i < found.length; i++) 'search#$i'];
    _addRows(ids, columns);
    // Alle Felder gebaut (nicht nur die sichtbaren), damit die Tastatur zu
    // jedem scrollen kann.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          for (final (i, entry) in found.indexed)
            _cell(ids[i], () => _select(entry), _stickerTile(entry)),
        ],
      ),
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
    var index = 0;
    String nextId() => '${section.id}#${index++}';
    final cells = <(String?, Widget)>[
      if (section.canCreate) (null, _createTile()),
      for (final entry in collapsed.shown)
        if (nextId() case final id)
          (id, _cell(id, () => _select(entry), _stickerTile(entry))),
      if (collapsed.hidden > 0 && section.collapsible)
        if (nextId() case final id)
          (
            id,
            _cell(
              id,
              () => setState(() => _expanded.add(section.id)),
              _moreTile(section, collapsed.hidden),
            ),
          ),
    ];
    _addRows([for (final cell in cells) cell.$1], columns);
    final tiles = [for (final cell in cells) cell.$2];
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
        // Messenger (Bewegung): „mehr“ klappt den Abschnitt auf.
        AnimatedSize(
          duration: Motion.of(context, Motion.medium),
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: GridView.count(
            crossAxisCount: columns,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: tiles,
          ),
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
                L10n.of(context).stickerCreate,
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
    return PanelBar(
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final section in sections)
                  PanelBarButton(
                    selected: _current == section.id,
                    tooltip: section.title,
                    onTap: () => _jumpTo(section),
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
