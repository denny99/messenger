import 'dart:async';
import 'dart:convert';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/recent_stickers_store.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'giphy.dart';

/// Messenger (GIFs): zuletzt gesendete GIFs je Konto, wie die Sticker.
final recentGifs = RecentItemsStore(
  keyPrefix: 'de.deltastone.recent_gifs.',
  maxItems: 20,
  isValid: (item) => GiphyGif.tryDecode(item) != null,
);

Future<void> addRecentGif(
  SharedPreferences store,
  Client client,
  GiphyGif gif,
) => recentGifs.add(store, client.userID, jsonEncode(gif.toJson()));

/// Messenger (GIFs): Tab „GIFs“ in der Emoji-/Sticker-Auswahl. Ohne
/// Schlüssel fragt er nach einem Giphy-API-Schlüssel, sonst Suche,
/// leer „Zuletzt“ und „Trending“.
class GifPicker extends StatefulWidget {
  final Client client;
  final void Function(GiphyGif gif) onSelected;

  const GifPicker({required this.client, required this.onSelected, super.key});

  @override
  State<GifPicker> createState() => _GifPickerState();
}

class _GifPickerState extends State<GifPicker> {
  final _search = TextEditingController();
  final _keyInput = TextEditingController();
  GiphyClient? _giphy;
  Timer? _debounce;
  List<GiphyGif>? _results;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final key = GiphyClient.apiKeyOf(widget.client);
    if (key != null) _useKey(key);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _giphy?.close();
    _search.dispose();
    _keyInput.dispose();
    super.dispose();
  }

  void _useKey(String key) {
    _giphy = GiphyClient(key);
    _load();
  }

  Future<void> _saveKey() async {
    final key = _keyInput.text.trim();
    if (key.isEmpty) return;
    try {
      await GiphyClient.saveApiKey(widget.client, key);
    } catch (e) {
      Logs().w('Giphy-Schlüssel nicht gespeichert: ${e.runtimeType}');
    }
    if (mounted) setState(() => _useKey(key));
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  Future<void> _load() async {
    final giphy = _giphy;
    if (giphy == null) return;
    final query = _search.text.trim();
    setState(() => _error = null);
    try {
      final gifs = query.isEmpty
          ? await giphy.trending()
          : await giphy.search(query);
      if (mounted && query == _search.text.trim()) {
        setState(() => _results = gifs);
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_giphy == null) return _buildKeyForm(theme);
    final query = _search.text.trim();
    final recent = query.isNotEmpty
        ? const <GiphyGif>[]
        : recentGifs
              .read(Matrix.of(context).store, widget.client.userID)
              .map(GiphyGif.tryDecode)
              .nonNulls
              .toList();
    return Material(
      color: theme.colorScheme.onInverseSurface,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            sliver: SliverToBoxAdapter(
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: theme.colorScheme.secondaryContainer,
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  contentPadding: EdgeInsets.zero,
                  hintText: L10n.of(context).gifSearch,
                  prefixIcon: const Icon(Icons.search_outlined),
                ),
              ),
            ),
          ),
          if (recent.isNotEmpty) ...[
            _header(theme, L10n.of(context).gifRecent),
            _grid(recent),
          ],
          if (query.isEmpty) _header(theme, L10n.of(context).gifTrending),
          if (_error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(switch (_error) {
                  final GiphyException e => e.message(L10n.of(context)),
                  final e => '$e',
                }, textAlign: TextAlign.center),
              ),
            )
          else if (_results == null)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator.adaptive()),
              ),
            )
          else
            // Messenger (Bewegung): neue Ergebnisse blenden ein.
            TweenAnimationBuilder<double>(
              key: ObjectKey(_results),
              tween: Tween(begin: 0, end: 1),
              duration: Motion.of(context, Motion.medium),
              curve: Motion.curve,
              builder: (context, opacity, sliver) =>
                  SliverOpacity(opacity: opacity, sliver: sliver),
              child: _grid(_results!),
            ),
          // Pflichtangabe der Giphy-API.
          _header(theme, 'Powered by GIPHY'),
        ],
      ),
    );
  }

  Widget _header(ThemeData theme, String text) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    sliver: SliverToBoxAdapter(
      child: Text(text, style: theme.textTheme.labelMedium),
    ),
  );

  Widget _grid(List<GiphyGif> gifs) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    sliver: SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 128,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: gifs.length,
      // Messenger (Bewegung): kleiner beim Drücken, größer mit der Maus.
      itemBuilder: (context, i) => PressScale(
        child: InkWell(
          onTap: () => widget.onSelected(gifs[i]),
          child: Tooltip(
            message: gifs[i].title,
            child: Image.network(
              gifs[i].previewUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildKeyForm(ThemeData theme) => Material(
    color: theme.colorScheme.onInverseSurface,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _keyInput,
          autocorrect: false,
          onSubmitted: (_) => _saveKey(),
          decoration: InputDecoration(
            labelText: L10n.of(context).gifApiKeyLabel,
            helperText: L10n.of(context).gifApiKeyHelp,
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saveKey,
            child: Text(L10n.of(context).save),
          ),
        ),
      ],
    ),
  );
}
