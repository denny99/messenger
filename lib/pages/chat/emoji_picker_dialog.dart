// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/panel_chrome.dart';
import 'package:material_ui/material_ui.dart';

class EmojiPickerDialog extends StatefulWidget {
  final OnEmojiSelected? onEmojiSelected;
  final OnBackspacePressed? onBackspacePressed;
  final Category? initCategory;
  final Color? backgroundColor;

  const EmojiPickerDialog({
    this.onEmojiSelected,
    this.onBackspacePressed,
    this.initCategory,
    this.backgroundColor,
    super.key,
  });

  @override
  EmojiPickerDialogState createState() => EmojiPickerDialogState();
}

class EmojiPickerDialogState extends State<EmojiPickerDialog> {
  final GlobalKey<EmojiPickerState> key = GlobalKey();
  final emojiUtils = EmojiPickerUtils();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return EmojiPicker(
      key: key,
      customWidget: (config, state, showSearchBar) => _EmojiPicker(
        config: config,
        state: state,
        backgroundColor:
            widget.backgroundColor ?? theme.colorScheme.onInverseSurface,
        onEmojiSelected: (category, emoji) {
          widget.onEmojiSelected?.call(category, emoji);
          emojiUtils.addEmojiToRecentlyUsed(key: key, emoji: emoji);
        },
        initCategory: widget.initCategory ?? Category.RECENT,
        onBackspacePressed: widget.onBackspacePressed,
      ),
      onBackspacePressed: widget.onBackspacePressed,
      config: Config(
        // Messenger: füllt den Platz, den der Aufrufer gibt (sonst 256).
        height: null,
        locale: Localizations.localeOf(context),
        skinToneConfig: SkinToneConfig(
          dialogBackgroundColor: Color.lerp(
            theme.colorScheme.surface,
            theme.colorScheme.primaryContainer,
            0.75,
          )!,
          indicatorColor: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _EmojiPicker extends StatefulWidget {
  final Config config;
  final EmojiViewState state;
  final Color backgroundColor;
  final OnEmojiSelected onEmojiSelected;
  final Category initCategory;

  /// Messenger: Löschen-Knopf rechts neben den Kategorien (die eigene Ansicht
  /// hat die Leiste des Pakets nicht mehr).
  final OnBackspacePressed? onBackspacePressed;

  const _EmojiPicker({
    required this.config,
    required this.state,
    required this.backgroundColor,
    required this.onEmojiSelected,
    required this.initCategory,
    this.onBackspacePressed,
  });

  @override
  State<_EmojiPicker> createState() => _EmojiPickerController();
}

class _EmojiPickerController extends State<_EmojiPicker>
    with SingleTickerProviderStateMixin {
  late final TabController tabController;
  late final PageController pageController;
  late final TextEditingController searchController;

  void onCategoryNavigationChanged() {
    final targetCategory = widget.state.categoryNavigationNotifier.value;
    if (targetCategory != null) {
      final index = widget.state.categoryEmoji.indexWhere(
        (element) => element.category == targetCategory,
      );
      if (index != -1) {
        final currentPage = pageController.page?.round();
        if (index != currentPage) {
          pageController.jumpToPage(index);
        }
      }
    }
  }

  @override
  void initState() {
    final targetCategory = widget.state.currentCategory ?? widget.initCategory;
    var initCategory = widget.state.categoryEmoji.indexWhere(
      (element) => element.category == targetCategory,
    );
    if (initCategory == -1) {
      initCategory = 0;
    }

    tabController = TabController(
      initialIndex: initCategory,
      length: widget.state.categoryEmoji.length,
      vsync: this,
    );
    pageController = PageController(initialPage: initCategory);
    // Messenger: Suche oben wie im Sticker-Fenster; solange gesucht wird,
    // stehen statt der Kategorien die Treffer da.
    searchController = TextEditingController()..addListener(_onSearch);

    widget.state.categoryNavigationNotifier.addListener(
      onCategoryNavigationChanged,
    );

    super.initState();
  }

  bool get searching => searchController.text.trim().isNotEmpty;

  bool _wasSearching = false;

  void _onSearch() {
    if (searching == _wasSearching) return;
    setState(() => _wasSearching = searching);
  }

  @override
  void dispose() {
    widget.state.categoryNavigationNotifier.removeListener(
      onCategoryNavigationChanged,
    );
    pageController.dispose();
    // Messenger: auch Tab- und Suchfeld-Controller freigeben.
    tabController.dispose();
    searchController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EmojiPickerView(this);
  }
}

class _EmojiPickerView extends StatelessWidget {
  final _EmojiPickerController controller;

  const _EmojiPickerView(this.controller);

  Widget buildEmojiCell(Emoji emoji, double emojiSize, double emojiBoxSize) {
    return EmojiCell.fromConfig(
      emoji: emoji,
      emojiSize: emojiSize,
      emojiBoxSize: emojiBoxSize,
      onEmojiSelected: controller.widget.onEmojiSelected,
      config: controller.widget.config,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final theme = Theme.of(context);
        final emojiSize = controller.widget.config.emojiViewConfig.getEmojiSize(
          constraints.maxWidth,
        );
        final emojiBoxSize = controller.widget.config.emojiViewConfig
            .getEmojiBoxSize(constraints.maxWidth);

        final categories = controller.widget.state.categoryEmoji;

        // Messenger: aufgebaut wie das Sticker-Fenster (sticker_panel.dart):
        // oben die Suche (mit Löschen-Knopf statt „Verwalten“), in der Mitte
        // die Emojis, unten die Leiste mit den Kategorien.
        return EmojiContainer(
          color: controller.widget.backgroundColor,
          buttonMode: ButtonMode.MATERIAL,
          child: ClipRect(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: PanelSearchField(
                          controller: controller.searchController,
                          hintText: L10n.of(context).search,
                        ),
                      ),
                      if (controller.widget.onBackspacePressed != null)
                        IconButton(
                          tooltip: L10n.of(context).delete,
                          icon: const Icon(Icons.backspace_outlined),
                          color: theme.colorScheme.primary,
                          onPressed: controller.widget.onBackspacePressed,
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                ),
                // Messenger (Bewegung): Suche und Kategorien blenden über.
                // Das Alte geht sofort, damit nie zwei PageViews am selben
                // PageController hängen.
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.fast),
                    reverseDuration: Duration.zero,
                    switchInCurve: Motion.curve,
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?current],
                    ),
                    child: controller.searching
                        ? _EmojiPickerSearch(
                            key: const ValueKey('search'),
                            state: controller.widget.state,
                            textController: controller.searchController,
                            backgroundColor: controller.widget.backgroundColor,
                            emojiCellBuilder: (emoji) =>
                                buildEmojiCell(emoji, emojiSize, emojiBoxSize),
                          )
                        : PageView.builder(
                            key: const ValueKey('browse'),
                            itemCount: categories.length,
                            controller: controller.pageController,
                            onPageChanged: (index) {
                              controller.tabController.animateTo(
                                index,
                                duration: kTabScrollDuration,
                              );
                              controller.widget.state.onCategoryChanged?.call(
                                categories[index].category,
                              );
                            },
                            itemBuilder: (context, index) {
                              final categoryEmoji = categories[index];

                              if (categoryEmoji.category == Category.RECENT) {
                                return _EmojiPickerSearch(
                                  state: controller.widget.state,
                                  textController: controller.searchController,
                                  backgroundColor:
                                      controller.widget.backgroundColor,
                                  emojiCellBuilder: (emoji) => buildEmojiCell(
                                    emoji,
                                    emojiSize,
                                    emojiBoxSize,
                                  ),
                                );
                              }

                              return GridView.builder(
                                key: const Key('emojiScrollView'),
                                scrollDirection: Axis.vertical,
                                primary: false,
                                padding: EdgeInsets.zero,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      childAspectRatio: 1,
                                      crossAxisCount: 10,
                                    ),
                                itemCount: categoryEmoji.emoji.length,
                                itemBuilder: (context, index) => buildEmojiCell(
                                  categoryEmoji.emoji[index],
                                  emojiSize,
                                  emojiBoxSize,
                                ),
                              );
                            },
                          ),
                  ),
                ),
                // Messenger (Bewegung): die Kategorien-Leiste klappt beim
                // Suchen weg und danach wieder auf.
                MotionReveal(
                  child: controller.searching
                      ? null
                      : PanelBar(
                          child: AnimatedBuilder(
                            animation: controller.tabController,
                            builder: (context, _) => Row(
                              children: [
                                const SizedBox(width: 6),
                                for (final (index, category)
                                    in categories.indexed)
                                  Expanded(
                                    child: PanelBarButton(
                                      width: null,
                                      selected:
                                          controller.tabController.index ==
                                          index,
                                      tooltip: _categoryName(
                                        L10n.of(context),
                                        category.category,
                                      ),
                                      onTap: () => controller.pageController
                                          .jumpToPage(index),
                                      child: Icon(
                                        getIconForCategory(
                                          const CategoryIcons(),
                                          category.category,
                                        ),
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                              ],
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Messenger: Name einer Kategorie für den Tooltip in der Leiste.
String _categoryName(L10n l10n, Category category) => switch (category) {
  Category.RECENT => l10n.stickerRecent,
  Category.SMILEYS => l10n.chatEmojiCategorySmileys,
  Category.ANIMALS => l10n.chatEmojiCategoryAnimals,
  Category.FOODS => l10n.chatEmojiCategoryFood,
  Category.ACTIVITIES => l10n.chatEmojiCategoryActivities,
  Category.TRAVEL => l10n.chatEmojiCategoryTravel,
  Category.OBJECTS => l10n.chatEmojiCategoryObjects,
  Category.SYMBOLS => l10n.chatEmojiCategorySymbols,
  Category.FLAGS => l10n.chatEmojiCategoryFlags,
};

class _EmojiPickerSearch extends StatefulWidget {
  final EmojiViewState state;
  final TextEditingController textController;
  final Color backgroundColor;
  final Function(Emoji emoji) emojiCellBuilder;

  const _EmojiPickerSearch({
    required this.state,
    required this.textController,
    required this.backgroundColor,
    required this.emojiCellBuilder,
    super.key,
  });

  @override
  _EmojiPickerSearchController createState() => _EmojiPickerSearchController();
}

class _EmojiPickerSearchController extends State<_EmojiPickerSearch> {
  final emojiUtils = EmojiPickerUtils();
  final results = List<Emoji>.empty(growable: true);
  bool showNoRecents = false;

  void updateResults(List<Emoji> emojis) {
    results
      ..clear()
      ..addAll(emojis);
  }

  void fetchRecents() {
    emojiUtils.getRecentEmojis().then((value) {
      if (!mounted) return;
      setState(() {
        if (value.isEmpty) {
          showNoRecents = true;
        }
        updateResults(value.map((e) => e.emoji).toList());
      });
    });
  }

  void onTextInputChanged() {
    setState(() {
      results.clear();
      showNoRecents = false;
    });
    _load();
  }

  void _load() {
    final text = widget.textController.text;
    if (text.isEmpty) {
      fetchRecents();
    } else {
      emojiUtils.searchEmoji(text, widget.state.categoryEmoji).then((value) {
        if (!mounted) return;
        setState(() => updateResults(value));
      });
    }
  }

  @override
  void initState() {
    // Messenger: als Trefferliste entsteht das Widget erst, wenn schon
    // etwas im Suchfeld steht; dann gleich danach suchen.
    _load();
    widget.textController.addListener(onTextInputChanged);
    super.initState();
  }

  @override
  void dispose() {
    widget.textController.removeListener(onTextInputChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _EmojiPickerSearchView(this);
  }
}

class _EmojiPickerSearchView extends StatelessWidget {
  final _EmojiPickerSearchController controller;

  const _EmojiPickerSearchView(this.controller);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Material(
          color: controller.widget.backgroundColor,
          // Messenger: kein SafeArea, das Fenster schwebt über der Eingabe.
          child: SafeArea(
            top: false,
            bottom: false,
            child: CustomScrollView(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: controller.showNoRecents
                      ? const _NoRecent()
                      : GridView.builder(
                          scrollDirection: Axis.vertical,
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                childAspectRatio: 1,
                                crossAxisCount: 10,
                              ),
                          itemCount: controller.results.length,
                          physics: const NeverScrollableScrollPhysics(),
                          itemBuilder: (BuildContext context, int index) =>
                              controller.widget.emojiCellBuilder(
                                controller.results[index],
                              ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NoRecent extends StatelessWidget {
  const _NoRecent();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(
          L10n.of(context).emoteKeyboardNoRecents,
          style: Theme.of(context).textTheme.bodyLarge,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
