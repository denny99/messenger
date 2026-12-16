import 'package:file_picker/file_picker.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/file_selector.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'sticker_import.dart';

enum _StickerSource { files, link }

/// Messenger (Sticker): „+“ im Sticker-Tab. Holt Bilder aus Dateien oder
/// von einem Link ins persönliche Paket (sticker_import.dart); danach
/// [onAdded], damit die Auswahl sie zeigt.
class AddStickerButton extends StatelessWidget {
  const AddStickerButton({
    required this.client,
    required this.onAdded,
    this.child,
    super.key,
  });

  final Client client;
  final VoidCallback onAdded;

  /// Statt des „+“-Symbols, etwa das Feld „Sticker erstellen“.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_StickerSource>(
      icon: child == null ? const Icon(Icons.add) : null,
      tooltip: L10n.of(context).stickerAdd,
      onSelected: (source) => switch (source) {
        _StickerSource.files => _fromFiles(context),
        _StickerSource.link => _fromLink(context),
      },
      child: child,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _StickerSource.files,
          child: ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: Text(L10n.of(context).stickerFromFiles),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: _StickerSource.link,
          child: ListTile(
            leading: const Icon(Icons.link),
            title: Text(L10n.of(context).stickerFromLink),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }

  Future<void> _fromFiles(BuildContext context) async {
    final files = await selectFiles(
      context,
      type: FileType.image,
      allowMultiple: true,
    );
    if (files.isEmpty || !context.mounted) return;
    await _add(context, () async {
      return [
        for (final file in files)
          (name: file.name, bytes: await file.readAsBytes()),
      ];
    });
  }

  Future<void> _fromLink(BuildContext context) async {
    final l10n = L10n.of(context);
    final input = await showTextInputDialog(
      context: context,
      title: l10n.stickerFromLinkTitle,
      message: l10n.stickerFromLinkMessage,
      hintText: 'https://…',
      okLabel: l10n.stickerAddButton,
      keyboardType: TextInputType.url,
      autocorrect: false,
      validator: (text) =>
          parseStickerLink(text) == null ? l10n.stickerLinkInvalid : null,
    );
    final url = input == null ? null : parseStickerLink(input);
    if (url == null || !context.mounted) return;
    await _add(context, () async => [await downloadStickerImage(l10n, url)]);
  }

  Future<void> _add(
    BuildContext context,
    Future<List<StickerImage>> Function() load,
  ) async {
    final l10n = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await showFutureLoadingDialog<int>(
      context: context,
      futureWithProgress: (setProgress) async =>
          addUserStickers(client, await load(), onProgress: setProgress),
    );
    final count = result.result;
    if (count == null || count == 0) return;
    onAdded();
    messenger.showSnackBar(SnackBar(content: Text(l10n.stickersAdded(count))));
  }
}
