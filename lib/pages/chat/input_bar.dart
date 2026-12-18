// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:cross_file/cross_file.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/pages/chat/attachments/pending_attachments.dart';
import 'package:fluffychat/pages/chat/trust_user_key_dialog.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/emoticon_formatter.dart';
import 'package:fluffychat/utils/markdown_context_builder.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:slugify/slugify.dart';

import '../../widgets/avatar.dart';
import '../../widgets/matrix.dart';
import 'command_hints.dart';

/// Messenger (Eingabe): Brücke zur Vorschlagsliste des Felds (`:`, `@`, `/`),
/// damit der Besitzer des Felds Enter und Tab an sie geben kann, statt zu
/// senden: offen ist die Liste, solange ihr Fenster steht.
class InputBarSuggestions {
  int _shown = 0;
  VoidCallback? _submit;

  /// Die Vorschlagsliste ist offen.
  bool get isShowing => _shown > 0 && _submit != null;

  /// Übernimmt den markierten Vorschlag (wie ein Tipp darauf).
  void selectHighlighted() => _submit?.call();
}

class InputBar extends StatelessWidget {
  final Room room;
  final int? minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<Uint8List?>? onSubmitImage;

  /// Gets content inserted by the keyboard (GIFs, stickers, images). Without
  /// it the content is sent right away.
  final ValueChanged<XFile>? onInsertFile;
  final FocusNode? focusNode;
  final TextEditingController? controller;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged;
  final bool? autofocus;
  final bool readOnly;
  final List<Emoji> suggestionEmojis;

  /// Messenger (Eingabe): siehe [InputBarSuggestions].
  final InputBarSuggestions? suggestions;

  /// Messenger (Eingabe): mit diesem Rückruf schlägt `:` auch Sticker vor;
  /// ein gewählter Sticker geht sofort raus, das `:wort` verschwindet.
  final ValueChanged<ImagePackImageContent>? onStickerSelected;

  const InputBar({
    required this.room,
    this.minLines,
    this.maxLines,
    this.keyboardType,
    this.onSubmitted,
    this.onSubmitImage,
    this.onInsertFile,
    this.focusNode,
    this.controller,
    required this.decoration,
    this.onChanged,
    this.autofocus,
    this.textInputAction,
    this.readOnly = false,
    required this.suggestionEmojis,
    this.suggestions,
    this.onStickerSelected,
    super.key,
  });

  /// Höchstens so viele Sticker hängt `:` an die Emojis an.
  static const maxStickerSuggestions = 12;

  List<Map<String, String?>> getSuggestions(TextEditingValue text) {
    if (text.selection.baseOffset != text.selection.extentOffset ||
        text.selection.baseOffset < 0) {
      return []; // no entries if there is selected text
    }
    final searchText = text.text.substring(0, text.selection.baseOffset);
    final ret = <Map<String, String?>>[];
    const maxResults = 30;

    final commandMatch = RegExp(r'^/(\w*)$').firstMatch(searchText);
    if (commandMatch != null) {
      final commandSearch = commandMatch[1]!.toLowerCase();
      for (final command in room.client.commands.keys) {
        if (command.contains(commandSearch)) {
          ret.add({'type': 'command', 'name': command});
        }

        if (ret.length > maxResults) return ret;
      }
    }
    final emojiMatch = RegExp(
      r'(?:\s|^):(?:([\p{L}\p{N}_-]+)~)?([\p{L}\p{N}_-]+)$',
      unicode: true,
    ).firstMatch(searchText);
    if (emojiMatch != null) {
      final packSearch = emojiMatch[1];
      final emoteSearch = emojiMatch[2]!.toLowerCase();
      final emotePacks = room.getImagePacks(ImagePackUsage.emoticon);
      if (packSearch == null || packSearch.isEmpty) {
        for (final pack in emotePacks.entries) {
          for (final emote in pack.value.images.entries) {
            if (emote.key.toLowerCase().contains(emoteSearch)) {
              ret.add({
                'type': 'emote',
                'name': emote.key,
                'pack': pack.key,
                'pack_avatar_url': pack.value.pack.avatarUrl?.toString(),
                'pack_display_name': pack.value.pack.displayName ?? pack.key,
                'mxc': emote.value.url.toString(),
              });
            }
            if (ret.length > maxResults) {
              break;
            }
          }
          if (ret.length > maxResults) {
            break;
          }
        }
      } else if (emotePacks[packSearch] != null) {
        for (final emote in emotePacks[packSearch]!.images.entries) {
          if (emote.key.toLowerCase().contains(emoteSearch)) {
            ret.add({
              'type': 'emote',
              'name': emote.key,
              'pack': packSearch,
              'pack_avatar_url': emotePacks[packSearch]!.pack.avatarUrl
                  ?.toString(),
              'pack_display_name':
                  emotePacks[packSearch]!.pack.displayName ?? packSearch,
              'mxc': emote.value.url.toString(),
            });
          }
          if (ret.length > maxResults) {
            break;
          }
        }
      }

      // aside of emote packs, also propose normal (tm) unicode emojis
      final matchingUnicodeEmojis = suggestionEmojis
          .where((emoji) => emoji.name.toLowerCase().contains(emoteSearch))
          .toList();

      // sort by the index of the search term in the name in order to have
      // best matches first
      // (thanks for the hint by github.com/nextcloud/circles devs)
      matchingUnicodeEmojis.sort((a, b) {
        final indexA = a.name.indexOf(emoteSearch);
        final indexB = b.name.indexOf(emoteSearch);
        if (indexA == -1 || indexB == -1) {
          if (indexA == indexB) return 0;
          if (indexA == -1) {
            return 1;
          } else {
            return 0;
          }
        }
        return indexA.compareTo(indexB);
      });
      for (final emoji in matchingUnicodeEmojis) {
        ret.add({
          'type': 'emoji',
          'emoji': emoji.emoji,
          'label': emoji.name,
          // Messenger (Eingabe): kurz statt der ganzen Stichwortliste.
          'match': emojiSuggestionLabel(emoji.name, emoteSearch).match,
          'hint': emojiSuggestionLabel(emoji.name, emoteSearch).hint,
          'current_word': ':$emoteSearch',
        });
        if (ret.length > maxResults) {
          break;
        }
      }

      // Messenger (Eingabe): nach den Emojis passende Sticker, nach
      // Kurzname oder Beschreibung, jede Datei einmal.
      if (onStickerSelected != null && (packSearch ?? '').isEmpty) {
        ret.addAll(stickerSuggestions(emoteSearch));
      }
    }
    final userMatch = RegExp(r'(?:\s|^)@([-\w]+)$').firstMatch(searchText);
    if (userMatch != null) {
      final userSearch = userMatch[1]!.toLowerCase();
      for (final user in room.getParticipants()) {
        if ((user.displayName != null &&
                (user.displayName!.toLowerCase().contains(userSearch) ||
                    slugify(
                      user.displayName!.toLowerCase(),
                    ).contains(userSearch))) ||
            user.id.localpart.toLowerCase().contains(userSearch)) {
          ret.add({
            'type': 'user',
            'mxid': user.id,
            'mention': user.mention,
            'displayname': user.displayName,
            'avatar_url': user.avatarUrl?.toString(),
          });
        }
        if (ret.length > maxResults) {
          break;
        }
      }
    }
    final roomMatch = RegExp(r'(?:\s|^)#([-\w]+)$').firstMatch(searchText);
    if (roomMatch != null) {
      final roomSearch = roomMatch[1]!.toLowerCase();
      for (final r in room.client.rooms) {
        if (r.getState(EventTypes.RoomTombstone) != null) {
          continue; // we don't care about tombstoned rooms
        }
        // Messenger: der versteckte Raum der mitgelieferten Sticker.
        if (isStickerRoom(r)) continue;
        final state = r.getState(EventTypes.RoomCanonicalAlias);
        if ((state != null &&
                ((state.content['alias'] is String &&
                        state.content
                            .tryGet<String>('alias')!
                            .localpart!
                            .toLowerCase()
                            .contains(roomSearch)) ||
                    (state.content['alt_aliases'] is List &&
                        (state.content['alt_aliases'] as List).any(
                          (l) =>
                              l is String &&
                              l.localpart!.toLowerCase().contains(roomSearch),
                        )))) ||
            (r.name.toLowerCase().contains(roomSearch))) {
          ret.add({
            'type': 'room',
            'mxid': (r.canonicalAlias.isNotEmpty) ? r.canonicalAlias : r.id,
            'displayname': r.getDisplayNameWithoutBots(),
            'avatar_url': r.avatar?.toString(),
          });
        }
        if (ret.length > maxResults) {
          break;
        }
      }
    }
    return ret;
  }

  /// Messenger (Eingabe): Sticker, deren Kurzname oder Beschreibung
  /// [search] enthält, für die `:`-Liste.
  List<Map<String, String?>> stickerSuggestions(String search) {
    final ret = <Map<String, String?>>[];
    final seen = <String>{};
    final query = search.toLowerCase();
    for (final pack in room.getImagePacks(ImagePackUsage.sticker).entries) {
      for (final sticker in pack.value.images.entries) {
        final body = sticker.value.body ?? '';
        if (!sticker.key.toLowerCase().contains(query) &&
            !body.toLowerCase().contains(query)) {
          continue;
        }
        if (!seen.add(sticker.value.url.toString())) continue;
        ret.add({
          'type': 'sticker',
          'name': sticker.key,
          'pack': pack.key,
          'mxc': sticker.value.url.toString(),
          'body': body,
          'pack_display_name': pack.value.pack.displayName ?? pack.key,
        });
        if (ret.length >= maxStickerSuggestions) return ret;
      }
    }
    return ret;
  }

  Widget buildSuggestion(
    BuildContext context,
    Map<String, String?> suggestion,
    void Function(Map<String, String?>) onSelected,
    Client? client, {
    // Messenger (Eingabe): mit den Pfeiltasten markiert.
    bool highlighted = false,
  }) {
    final theme = Theme.of(context);
    const size = 30.0;
    final tileColor = highlighted ? theme.colorScheme.secondaryContainer : null;
    if (suggestion['type'] == 'command') {
      final command = suggestion['name']!;
      final hint = commandHint(L10n.of(context), command);
      return Tooltip(
        message: hint,
        waitDuration: const Duration(days: 1), // don't show on hover
        child: ListTile(
          tileColor: tileColor,
          onTap: () => onSelected(suggestion),
          title: Text(
            commandExample(command),
            style: const TextStyle(fontFamily: 'RobotoMono'),
          ),
          subtitle: Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ),
      );
    }
    if (suggestion['type'] == 'emoji') {
      final label = suggestion['label']!;
      final hint = suggestion['hint'] ?? '';
      return Tooltip(
        message: label,
        waitDuration: const Duration(days: 1), // don't show on hover
        // Messenger (Eingabe): das passende Stichwort, dahinter grau zwei
        // weitere; die ganze Liste steht im Tooltip.
        child: ListTile(
          tileColor: tileColor,
          dense: true,
          onTap: () => onSelected(suggestion),
          leading: SizedBox.square(
            dimension: size,
            child: Center(
              child: Text(
                suggestion['emoji']!,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: suggestion['match'] ?? label,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (hint.isNotEmpty)
                  TextSpan(
                    text: '  $hint',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    if (suggestion['type'] == 'sticker') {
      final body = suggestion['body'] ?? '';
      return ListTile(
        tileColor: tileColor,
        onTap: () => onSelected(suggestion),
        leading: MxcImage(
          key: ValueKey('sticker_${suggestion['mxc']}'),
          uri: Uri.tryParse(suggestion['mxc'] ?? ''),
          width: size * 1.5,
          height: size * 1.5,
          fit: BoxFit.contain,
          isThumbnail: false,
        ),
        title: Text(
          suggestion['name']!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          body.isEmpty
              ? L10n.of(context).chatStickerSuggestionSend(
                  suggestion['pack_display_name'] ?? '',
                )
              : L10n.of(context).chatStickerSuggestionBody(body),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
      );
    }
    if (suggestion['type'] == 'emote') {
      return ListTile(
        tileColor: tileColor,
        onTap: () => onSelected(suggestion),
        leading: MxcImage(
          // ensure proper ordering ...
          key: ValueKey(suggestion['name']),
          uri: suggestion['mxc'] is String
              ? Uri.parse(suggestion['mxc'] ?? '')
              : null,
          width: size,
          height: size,
          isThumbnail: false,
        ),
        title: Row(
          crossAxisAlignment: .center,
          children: <Widget>[
            Text(suggestion['name']!),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Opacity(
                  opacity: suggestion['pack_avatar_url'] != null ? 0.8 : 0.5,
                  child: suggestion['pack_avatar_url'] != null
                      ? Avatar(
                          mxContent: Uri.tryParse(
                            suggestion.tryGet<String>('pack_avatar_url') ?? '',
                          ),
                          name: suggestion.tryGet<String>('pack_display_name'),
                          size: size * 0.9,
                          client: client,
                        )
                      : Text(suggestion['pack_display_name']!),
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (suggestion['type'] == 'user' || suggestion['type'] == 'room') {
      final url = Uri.parse(suggestion['avatar_url'] ?? '');
      return ListTile(
        tileColor: tileColor,
        onTap: () => onSelected(suggestion),
        leading: Avatar(
          mxContent: url,
          name:
              suggestion.tryGet<String>('displayname') ??
              suggestion.tryGet<String>('mxid'),
          size: size,
          client: client,
        ),
        title: Text(suggestion['displayname'] ?? suggestion['mxid']!),
      );
    }
    return const SizedBox.shrink();
  }

  String insertSuggestion(Map<String, String?> suggestion) {
    // baseOffset is -1 when there is no valid selection.
    final cursor = controller!.selection.baseOffset < 0
        ? controller!.text.length
        : controller!.selection.baseOffset;
    final replaceText = controller!.text.substring(0, cursor);
    var startText = '';
    final afterText = replaceText == controller!.text
        ? ''
        : controller!.text.substring(cursor + 1);
    var insertText = '';
    if (suggestion['type'] == 'command') {
      insertText = '${suggestion['name']!} ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'^(/\w*)$'),
        (Match m) => '/$insertText',
      );
    }
    if (suggestion['type'] == 'emoji') {
      insertText = '${suggestion['emoji']!} ';
      startText = replaceText.replaceAllMapped(
        suggestion['current_word']!,
        (Match m) => insertText,
      );
    }
    if (suggestion['type'] == 'emote') {
      var isUnique = true;
      final insertEmote = suggestion['name'];
      final insertPack = suggestion['pack'];
      final emotePacks = room.getImagePacks(ImagePackUsage.emoticon);
      for (final pack in emotePacks.entries) {
        if (pack.key == insertPack) {
          continue;
        }
        for (final emote in pack.value.images.entries) {
          if (emote.key == insertEmote) {
            isUnique = false;
            break;
          }
        }
        if (!isUnique) {
          break;
        }
      }
      insertText = ':${isUnique ? '' : '${insertPack!}~'}$insertEmote: ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(:(?:[-\w]+~)?[-\w]+)$'),
        (Match m) => '${m[1]}$insertText',
      );
    }
    if (suggestion['type'] == 'sticker') {
      // Messenger (Eingabe): der Sticker geht raus, das `:wort` verschwindet.
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^):(?:[\p{L}\p{N}_-]+~)?[\p{L}\p{N}_-]+$', unicode: true),
        (Match m) => m[1]!,
      );
    }
    if (suggestion['type'] == 'user') {
      insertText = '${suggestion['mention']!} ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(@[-\w]+)$'),
        (Match m) => '${m[1]}$insertText',
      );
    }
    if (suggestion['type'] == 'room') {
      insertText = '${suggestion['mxid']!} ';
      startText = replaceText.replaceAllMapped(
        RegExp(r'(\s|^)(#[-\w]+)$'),
        (Match m) => '${m[1]}$insertText',
      );
    }

    return startText + afterText;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Autocomplete<Map<String, String?>>(
      key: Key('chat_input_field'),
      focusNode: focusNode,
      textEditingController: controller,
      optionsBuilder: getSuggestions,
      onSelected: (suggestion) {
        if (suggestion['type'] != 'sticker') return;
        final sticker = room
            .getImagePacks(ImagePackUsage.sticker)[suggestion['pack']]
            ?.images[suggestion['name']];
        if (sticker != null) onStickerSelected?.call(sticker);
      },
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        suggestions?._submit = onFieldSubmitted;
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(AppSettings.fontSizeFactor.value),
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            readOnly: readOnly,
            onEditingComplete: () {
              // To not lose focus on iOS:
              // https://github.com/krille-chan/fluffychat/issues/2784
            },
            contextMenuBuilder: (c, e) => MarkdownContextBuilder(
              editableTextState: e,
              controller: controller,
              onPasteImage: PlatformInfos.isIOS && onSubmitImage != null
                  ? () async {
                      final scaffoldMessenger = ScaffoldMessenger.of(context);
                      final l10n = L10n.of(context);
                      final image = await Pasteboard.image;
                      if (image == null) {
                        scaffoldMessenger.showSnackBar(
                          SnackBar(content: Text(l10n.noImageInClipboard)),
                        );
                        return;
                      }
                      onSubmitImage!(image);
                    }
                  : null,
            ),
            contentInsertionConfiguration: ContentInsertionConfiguration(
              onContentInserted: (KeyboardInsertedContent content) async {
                final data = content.data;
                final onInsertFile = this.onInsertFile;
                if (data != null && onInsertFile != null) {
                  onInsertFile(
                    namedXFileFromData(
                      data,
                      name: content.uri.split('/').last,
                      mimeType: content.mimeType,
                    ),
                  );
                  return;
                }
                final proceed = await showTrustUserInRoomDialog(context, room);
                if (!proceed) return;
                if (data == null) return;

                final file = MatrixFile(
                  mimeType: content.mimeType,
                  bytes: data,
                  name: content.uri.split('/').last,
                );
                room.sendFileEvent(file, shrinkImageMaxDimension: 1600);
              },
            ),
            minLines: minLines,
            maxLines: maxLines,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autofocus: autofocus!,
            inputFormatters: [
              const EmoticonFormatter(),
              LengthLimitingTextInputFormatter((maxPDUSize / 3).floor()),
            ],
            onSubmitted: (text) {
              // fix for library for now
              // it sets the types for the callback incorrectly
              onSubmitted!(text);
            },
            maxLength: AppSettings.textMessageMaxLength.value,
            decoration: decoration,
            onChanged: (text) {
              // fix for the library for now
              // it sets the types for the callback incorrectly
              onChanged!(text);
            },
            textCapitalization: TextCapitalization.sentences,
          ),
        );
      },
      optionsViewBuilder: (c, onSelected, s) {
        final options = s.toList();
        return _ShownWhileMounted(
          suggestions: suggestions,
          child: Material(
            elevation: theme.appBarTheme.scrolledUnderElevation ?? 4,
            shadowColor: theme.appBarTheme.shadowColor,
            borderRadius: BorderRadius.circular(AppConfig.borderRadius),
            clipBehavior: Clip.hardEdge,
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              // Messenger (Eingabe): die mit den Pfeiltasten markierte Zeile
              // hervorheben und sichtbar halten.
              itemBuilder: (context, i) {
                final highlighted =
                    AutocompleteHighlightedOption.of(context) == i;
                if (highlighted) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) {
                      Scrollable.ensureVisible(context, alignment: 0.5);
                    }
                  });
                }
                return buildSuggestion(
                  c,
                  options[i],
                  onSelected,
                  Matrix.of(context).client,
                  highlighted: highlighted,
                );
              },
            ),
          ),
        );
      },
      displayStringForOption: insertSuggestion,
      optionsViewOpenDirection: OptionsViewOpenDirection.up,
    );
  }
}

/// Messenger (Eingabe): meldet [suggestions], dass die Vorschlagsliste
/// offen ist, solange sie im Baum steht.
class _ShownWhileMounted extends StatefulWidget {
  final InputBarSuggestions? suggestions;
  final Widget child;

  const _ShownWhileMounted({required this.suggestions, required this.child});

  @override
  State<_ShownWhileMounted> createState() => _ShownWhileMountedState();
}

class _ShownWhileMountedState extends State<_ShownWhileMounted> {
  @override
  void initState() {
    super.initState();
    widget.suggestions?._shown++;
  }

  @override
  void dispose() {
    widget.suggestions?._shown--;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Stichwörter, die fast jedes Gesicht trägt und die nichts unterscheiden.
const _plainEmojiWords = {
  'gesicht',
  'smiley',
  'face',
  'smile',
  'smiling',
  'mund',
  'mouth',
  'augen',
  'eyes',
  'offen',
  'open',
};

/// Messenger (Eingabe): kurze Beschriftung eines Emoji-Vorschlags. Die
/// Namen aus emoji_picker_flutter sind Stichwortlisten („Boden | Gesicht |
/// haha | …“): [match] sind die Stichwörter, die [search] enthalten,
/// [hint] bis zu zwei weitere, die das Emoji unterscheiden.
({String match, String hint}) emojiSuggestionLabel(String name, String search) {
  final words = [
    for (final w in name.split('|'))
      if (w.trim().isNotEmpty) w.trim(),
  ];
  if (words.isEmpty) return (match: name, hint: '');
  final q = search.toLowerCase();
  final matching = [
    for (final w in words)
      if (q.isNotEmpty && w.toLowerCase().contains(q)) w,
  ];
  final match = matching.isEmpty ? words.first : matching.take(2).join(', ');
  final others = [
    for (final w in words)
      if (!matching.contains(w) &&
          w != match &&
          !_plainEmojiWords.contains(w.toLowerCase()))
        w,
  ];
  return (match: match, hint: others.take(2).join(', '));
}
