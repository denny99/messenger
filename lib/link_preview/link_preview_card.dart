// Messenger: die Karte unter einem Link in einer Nachricht.
//
// Aufbau: Akzentleiste links, Zeile mit Symbol und Seitenname (bei
// Muster-Karten dazu die Art, etwa „Pull Request“), Titel, Beschreibung,
// Bild (groß darunter oder klein rechts), Felder, Buttons zum Öffnen.
// Farben kommen vom Aufrufer (Text- und Link-Farbe der Blase), die selbst aus
// dem Theme stammen.

import 'dart:typed_data';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/client_download_content_extension.dart';
import 'package:fluffychat/utils/url_launcher.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'card_icons.dart';
import 'link_preview_model.dart';

extension LinkPreviewFieldKindLabel on LinkPreviewFieldKind {
  String label(L10n l10n) => switch (this) {
    LinkPreviewFieldKind.author => l10n.linkPreviewFieldAuthor,
    LinkPreviewFieldKind.published => l10n.linkPreviewFieldPublished,
    LinkPreviewFieldKind.price => l10n.linkPreviewFieldPrice,
    LinkPreviewFieldKind.rating => l10n.linkPreviewFieldRating,
    LinkPreviewFieldKind.startDate => l10n.linkPreviewFieldStartDate,
    LinkPreviewFieldKind.location => l10n.linkPreviewFieldLocation,
    LinkPreviewFieldKind.duration => l10n.linkPreviewFieldDuration,
  };
}

extension LinkPreviewKindLabel on LinkPreviewKind {
  String label(L10n l10n) => switch (this) {
    LinkPreviewKind.pullRequest => l10n.linkPreviewKindPullRequest,
    LinkPreviewKind.issue => l10n.linkPreviewKindIssue,
    LinkPreviewKind.commit => l10n.linkPreviewKindCommit,
    LinkPreviewKind.repository => l10n.linkPreviewKindRepository,
    LinkPreviewKind.ticket => l10n.linkPreviewKindTicket,
    LinkPreviewKind.wiki => l10n.linkPreviewKindWiki,
    LinkPreviewKind.release => l10n.linkPreviewKindRelease,
  };
}

class LinkPreviewCard extends StatelessWidget {
  final LinkPreview preview;
  final Color textColor;
  final Color accentColor;

  /// Bilder von fremden Servern laden (aus in verschlüsselten Chats ohne
  /// Einstellung, dann nur mxc-Bilder vom eigenen Homeserver).
  final bool allowRemoteImages;
  final Client? client;

  static const double maxWidth = 420;
  static const double largeImageMaxHeight = 220;
  static const double smallImageSize = 64;
  static const double imageOnlyMaxHeight = 320;

  const LinkPreviewCard({
    super.key,
    required this.preview,
    required this.textColor,
    required this.accentColor,
    this.allowRemoteImages = true,
    this.client,
  });

  void _open(BuildContext context, String url) =>
      UrlLauncher(context, url).launchUrl();

  Widget? _image(double? width, double? height, BoxFit fit) {
    final url = preview.imageUrl;
    if (url == null || preview.isImageOnly) return null;
    return _PreviewImage(
      url: url,
      encryption: preview.imageEncryption,
      width: width,
      height: height,
      fit: fit,
      allowRemote: allowRemoteImages,
      client: client,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (preview.isImageOnly) return _imageOnly(context);
    return _card(context);
  }

  /// Direkter Bild-Link: nur das Bild, in natürlicher Form. Lädt es nicht,
  /// erscheint eine schlichte Karte mit dem Host, damit der Link nicht
  /// verschwindet.
  Widget _imageOnly(BuildContext context) {
    final fallback = _card(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: imageOnlyMaxHeight,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: GestureDetector(
          onTap: () => _open(context, preview.url),
          child: _PreviewImage(
            url: preview.imageUrl!,
            encryption: preview.imageEncryption,
            width: null,
            height: null,
            fit: BoxFit.contain,
            allowRemote: allowRemoteImages,
            client: client,
            onError: fallback,
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final muted = textColor.withAlpha(180);
    final kindLabel = preview.kind?.label(l10n);
    final site = preview.siteName ?? preview.host;
    final title = preview.title ?? kindLabel;
    final siteLine = [
      site,
      if (kindLabel != null && preview.title != null) kindLabel,
    ].join(' · ');

    // Felder, die nur den Titel wiederholen (Forge: „Ticket GKFA-63“ unter dem
    // Titel GKFA-63), fallen weg.
    final fields = [
      for (final f in preview.fields)
        if (f.value != title) f,
    ];
    final large = preview.largeImage ? _image(null, null, BoxFit.cover) : null;
    final small = preview.largeImage
        ? null
        : _image(smallImageSize, smallImageSize, BoxFit.cover);

    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _SiteIcon(
              url: preview.iconUrl,
              color: muted,
              allowRemote: allowRemoteImages,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                siteLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(color: muted),
              ),
            ),
          ],
        ),
        if (title != null) ...[
          const SizedBox(height: 4),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (preview.description != null) ...[
          const SizedBox(height: 2),
          Text(
            preview.description!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: textColor),
          ),
        ],
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: textColor.withAlpha(20),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, preview.url),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: accentColor, width: 4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: texts),
                      if (small != null) ...[
                        const SizedBox(width: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: small,
                        ),
                      ],
                    ],
                  ),
                ),
                if (fields.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                    child: fields.any((f) => f.icon != null)
                        ? _FieldRows(
                            fields: fields,
                            textColor: textColor,
                            labelColor: muted,
                            allowRemoteImages: allowRemoteImages,
                          )
                        : _Fields(
                            fields: fields,
                            textColor: textColor,
                            labelColor: muted,
                          ),
                  ),
                if (large != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: largeImageMaxHeight,
                    ),
                    child: AspectRatio(aspectRatio: 1.91, child: large),
                  ),
                if (preview.buttons.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
                    child: Wrap(
                      spacing: 4,
                      children: [
                        for (final b in preview.buttons)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: accentColor,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => _open(context, b.url),
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text(b.label),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Fields extends StatelessWidget {
  final List<LinkPreviewField> fields;
  final Color textColor;
  final Color labelColor;

  const _Fields({
    required this.fields,
    required this.textColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(color: labelColor);
    final valueStyle = theme.textTheme.bodySmall?.copyWith(color: textColor);
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final f in fields)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (f.label != null || f.kind != null)
                  Text(
                    f.label ?? f.kind!.label(l10n),
                    style: labelStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                Text(
                  f.value,
                  style: valueStyle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Felder als Zeilen wie in Google Chat (`decoratedText`): Symbol links,
/// darüber klein die Bezeichnung, darunter der Wert.
class _FieldRows extends StatelessWidget {
  final List<LinkPreviewField> fields;
  final Color textColor;
  final Color labelColor;
  final bool allowRemoteImages;

  const _FieldRows({
    required this.fields,
    required this.textColor,
    required this.labelColor,
    required this.allowRemoteImages,
  });

  static const double iconSize = 20;

  Widget _icon(String? name) {
    if (name == null) return const SizedBox(width: iconSize);
    // Unbekannte Namen und http-URLs ohne Erlaubnis: neutrales Symbol.
    final named = Icon(cardIcon(name), size: iconSize, color: labelColor);
    if (!name.startsWith('http') || !allowRemoteImages) return named;
    return Image.network(
      name,
      width: iconSize,
      height: iconSize,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => named,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(color: labelColor);
    final valueStyle = theme.textTheme.bodyMedium?.copyWith(color: textColor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, f) in fields.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _icon(f.icon),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (f.label != null || f.kind != null)
                        Text(
                          f.label ?? f.kind!.label(l10n),
                          style: labelStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        f.value,
                        style: valueStyle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SiteIcon extends StatelessWidget {
  final String? url;
  final Color color;
  final bool allowRemote;

  const _SiteIcon({
    required this.url,
    required this.color,
    required this.allowRemote,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(Icons.link, size: 16, color: color);
    final url = this.url;
    if (url == null || !allowRemote || !url.startsWith('http')) {
      return fallback;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Image.network(
        url,
        width: 16,
        height: 16,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _PreviewImage extends StatelessWidget {
  final String url;
  final Map<String, Object?>? encryption;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool allowRemote;
  final Client? client;

  /// Statt nichts, wenn das Bild nicht lädt (Bild-Links ohne Karte).
  final Widget? onError;

  const _PreviewImage({
    this.onError,
    required this.url,
    required this.encryption,
    required this.width,
    required this.height,
    required this.fit,
    required this.allowRemote,
    required this.client,
  });

  @override
  Widget build(BuildContext context) {
    final placeholder = SizedBox(width: width, height: height);
    final uri = Uri.tryParse(url);
    if (uri == null) return const SizedBox.shrink();
    if (uri.scheme == 'mxc') {
      final client = this.client;
      if (client == null) return const SizedBox.shrink();
      if (encryption != null) {
        return FutureBuilder<Uint8List?>(
          future: _decrypted(client, uri, encryption!),
          builder: (context, snapshot) {
            final data = snapshot.data;
            if (data == null) return placeholder;
            return Image.memory(
              data,
              width: width,
              height: height,
              fit: fit,
              errorBuilder: (_, _, _) => onError ?? const SizedBox.shrink(),
            );
          },
        );
      }
      return MxcImage(
        uri: uri,
        client: client,
        width: width,
        height: height,
        fit: fit,
        isThumbnail: true,
        placeholder: (_) => placeholder,
      );
    }
    if (!allowRemote) return onError ?? const SizedBox.shrink();
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => onError ?? const SizedBox.shrink(),
    );
  }

  static final Map<String, Future<Uint8List?>> _decryptCache = {};

  static Future<Uint8List?> _decrypted(
    Client client,
    Uri uri,
    Map<String, Object?> file,
  ) => _decryptCache[uri.toString()] ??= () async {
    try {
      final data = await client.downloadMxcCached(uri);
      final key = file['key'];
      final hashes = file['hashes'];
      final iv = file['iv'];
      if (key is! Map || hashes is! Map || iv is! String) return null;
      return await client.nativeImplementations.decryptFile(
        EncryptedFile(
          data: data,
          k: key['k'] as String,
          iv: iv,
          sha256: hashes['sha256'] as String,
        ),
      );
    } catch (e) {
      Logs().v('[LinkPreview] Bild nicht entschlüsselt', e);
      return null;
    }
  }();
}
