// Messenger: Datenmodell der Link-Karten (siehe link_preview_service.dart).
//
// Eine Karte entsteht aus einer von mehreren Quellen. Sichtbare Bezeichnungen
// stehen hier nie übersetzt drin: Felder aus Seiten-Metadaten tragen eine
// `LinkPreviewFieldKind`, die erst das Widget übersetzt. Texte, die aus einer
// Karte selbst kommen (Google Chat, Adaptive Cards), sind Daten und bleiben,
// wie sie sind.

/// Woher die Karte stammt; das Widget zeigt danach nichts anders an, der
/// Cache und die Tests brauchen es.
enum LinkPreviewSource {
  /// Von der Bridge oder dem sendenden Client in die Nachricht gelegt
  /// (`com.beeper.linkpreviews`, `m.url_previews`).
  bundled,

  /// Google-Chat-Karte (`cardsV2`) aus der Nachricht oder einem Bezugs-Event.
  googleChatCard,

  /// Adaptive Card aus der Nachricht oder einem Bezugs-Event.
  adaptiveCard,

  /// Vom Gerät abgerufen und aus HTML, oEmbed und JSON-LD gelesen.
  page,

  /// Über `/preview_url` des Homeservers.
  homeserver,

  /// Ohne Netz aus der Form der URL (GitHub, Forge …).
  pattern,
}

/// Bekannte Arten von Feldern, die das Widget übersetzt.
enum LinkPreviewFieldKind {
  author,
  published,
  price,
  rating,
  startDate,
  location,
  duration,
}

/// Bekannte Arten von Zielen, deren Name das Widget übersetzt (Muster-Karten).
enum LinkPreviewKind {
  pullRequest,
  issue,
  commit,
  repository,
  ticket,
  wiki,
  release,
}

class LinkPreviewField {
  /// Bezeichnung aus der Karte selbst (nicht übersetzt).
  final String? label;

  /// Bekannte Art, wenn [label] fehlt.
  final LinkPreviewFieldKind? kind;
  final String value;

  /// Symbol vor der Zeile, wie es die Karte nennt: ein Material-Symbol
  /// (`bookmark`), ein `knownIcon` von Google Chat (`BOOKMARK`) oder eine
  /// http(s)-URL. Das Widget löst es auf.
  final String? icon;

  const LinkPreviewField({
    this.label,
    this.kind,
    required this.value,
    this.icon,
  });

  Map<String, Object?> toJson() => {
    if (label != null) 'label': label,
    if (kind != null) 'kind': kind!.name,
    'value': value,
    if (icon != null) 'icon': icon,
  };

  static LinkPreviewField? fromJson(Object? json) {
    if (json is! Map) return null;
    final value = json['value'];
    if (value is! String) return null;
    return LinkPreviewField(
      label: json['label'] as String?,
      kind: LinkPreviewFieldKind.values.asNameMap()[json['kind']],
      value: value,
      icon: json['icon'] as String?,
    );
  }
}

class LinkPreviewButton {
  final String label;
  final String url;

  const LinkPreviewButton({required this.label, required this.url});

  Map<String, Object?> toJson() => {'label': label, 'url': url};

  static LinkPreviewButton? fromJson(Object? json) {
    if (json is! Map) return null;
    final label = json['label'];
    final url = json['url'];
    if (label is! String || url is! String) return null;
    return LinkPreviewButton(label: label, url: url);
  }
}

/// Verschlüsseltes Bild einer Bridge-Vorschau (`beeper:image:encryption`),
/// im Format eines Matrix-`EncryptedFile`-JSON.
typedef EncryptedImageInfo = Map<String, Object?>;

class LinkPreview {
  /// Die URL aus der Nachricht, für die die Karte steht.
  final String url;
  final LinkPreviewSource source;
  final String? siteName;
  final String? title;
  final String? description;

  /// http(s)- oder mxc-URL des Bildes.
  final String? imageUrl;

  /// Bild groß über die Breite der Karte statt klein daneben.
  final bool largeImage;

  /// Schlüssel, falls [imageUrl] ein verschlüsseltes mxc-Bild ist.
  final EncryptedImageInfo? imageEncryption;
  final String? iconUrl;
  final LinkPreviewKind? kind;
  final List<LinkPreviewField> fields;
  final List<LinkPreviewButton> buttons;

  const LinkPreview({
    required this.url,
    required this.source,
    this.siteName,
    this.title,
    this.description,
    this.imageUrl,
    this.largeImage = false,
    this.imageEncryption,
    this.iconUrl,
    this.kind,
    this.fields = const [],
    this.buttons = const [],
  });

  /// Lohnt es, eine Karte zu zeigen?
  bool get hasContent =>
      (title?.isNotEmpty ?? false) ||
      (description?.isNotEmpty ?? false) ||
      imageUrl != null ||
      fields.isNotEmpty;

  /// Nur ein Bild ohne Text (direkter Bild-Link): ohne Kartenrahmen zeigen,
  /// wie Discord.
  bool get isImageOnly =>
      imageUrl != null &&
      title == null &&
      description == null &&
      fields.isEmpty &&
      buttons.isEmpty;

  /// Die Host-Angabe, wenn die Seite keinen Namen nennt.
  String get host {
    final h = Uri.tryParse(url)?.host ?? '';
    return h.startsWith('www.') ? h.substring(4) : h;
  }

  Map<String, Object?> toJson() => {
    'url': url,
    'source': source.name,
    if (siteName != null) 'site_name': siteName,
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (imageUrl != null) 'image_url': imageUrl,
    if (largeImage) 'large_image': true,
    if (imageEncryption != null) 'image_encryption': imageEncryption,
    if (iconUrl != null) 'icon_url': iconUrl,
    if (kind != null) 'kind': kind!.name,
    if (fields.isNotEmpty) 'fields': [for (final f in fields) f.toJson()],
    if (buttons.isNotEmpty) 'buttons': [for (final b in buttons) b.toJson()],
  };

  static LinkPreview? fromJson(Object? json) {
    if (json is! Map) return null;
    final url = json['url'];
    final source = LinkPreviewSource.values.asNameMap()[json['source']];
    if (url is! String || source == null) return null;
    final enc = json['image_encryption'];
    return LinkPreview(
      url: url,
      source: source,
      siteName: json['site_name'] as String?,
      title: json['title'] as String?,
      description: json['description'] as String?,
      imageUrl: json['image_url'] as String?,
      largeImage: json['large_image'] == true,
      imageEncryption: enc is Map ? enc.cast<String, Object?>() : null,
      iconUrl: json['icon_url'] as String?,
      kind: LinkPreviewKind.values.asNameMap()[json['kind']],
      fields: [
        for (final f in (json['fields'] as List? ?? const []))
          ?LinkPreviewField.fromJson(f),
      ],
      buttons: [
        for (final b in (json['buttons'] as List? ?? const []))
          ?LinkPreviewButton.fromJson(b),
      ],
    );
  }

  LinkPreview copyWith({
    String? siteName,
    String? iconUrl,
    LinkPreviewKind? kind,
  }) => LinkPreview(
    url: url,
    source: source,
    siteName: siteName ?? this.siteName,
    title: title,
    description: description,
    imageUrl: imageUrl,
    largeImage: largeImage,
    imageEncryption: imageEncryption,
    iconUrl: iconUrl ?? this.iconUrl,
    kind: kind ?? this.kind,
    fields: fields,
    buttons: buttons,
  );
}
