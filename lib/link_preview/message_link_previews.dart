// Messenger: sammelt die Karten einer Nachricht und zeigt sie unter dem Text.
//
// Quellen in dieser Reihenfolge:
// 1. Bezugs-Events `com.deltastone.link_preview` (Vorschau-Dienst am Server),
// 2. `com.deltastone.cards` im Inhalt (Bots, Bridges mit fertigen Karten),
// 3. `com.beeper.linkpreviews` / `m.url_previews` im Inhalt (Bridges),
// 4. Abruf über LinkPreviewService (Gerät, dann Homeserver, dann Muster).
//
// Datenschutz: In verschlüsselten Chats ruft die App nichts ab, wenn
// `AppSettings.linkPreviewsEncrypted` aus ist (Standard: an). Karten aus 1–3 und die
// Muster-Karten ohne Netz erscheinen trotzdem, nur ohne fremde Bilder.

import 'package:fluffychat/config/setting_keys.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'card_formats.dart';
import 'link_preview_card.dart';
import 'link_preview_model.dart';
import 'link_preview_service.dart';
import 'url_patterns.dart';

/// Höchstens so viele Karten je Nachricht.
const maxLinkPreviewsPerMessage = 2;

/// Darf die App für Nachrichten in [room] Links abrufen?
bool linkPreviewNetworkAllowed(Room room) =>
    AppSettings.linkPreviews.value &&
    (!room.encrypted || AppSettings.linkPreviewsEncrypted.value);

/// Karten, die schon im Event oder seinen Bezugs-Events stehen.
List<LinkPreview> embeddedPreviews(Event event, {Timeline? timeline}) {
  final out = <LinkPreview>[];
  final related =
      timeline?.aggregatedEvents[event.eventId]?[RelationshipTypes.reference];
  if (related != null) {
    for (final e in related) {
      if (e.type != linkPreviewEventType) continue;
      final p = previewFromCardEntry(e.content);
      if (p != null) out.add(p);
    }
  }
  out.addAll(contentCards(event.content));
  out.addAll(bundledPreviews(event.content));
  // Je URL nur die erste (wichtigste) Karte.
  final seen = <String>{};
  return [
    for (final p in out)
      if (seen.add(p.url)) p,
  ];
}

class MessageLinkPreviews extends StatefulWidget {
  final Event event;
  final Timeline? timeline;
  final Color textColor;
  final Color accentColor;
  final LinkPreviewService? service;

  /// Der Text der Nachricht. Besteht die Nachricht nur aus einem Link und gibt
  /// es dafür eine Karte, ersetzt die Karte den Text (wie bei iMessage, bei
  /// Bild-Links wie bei Discord); sonst steht der Text über den Karten.
  final Widget text;

  const MessageLinkPreviews({
    super.key,
    required this.event,
    required this.timeline,
    required this.textColor,
    required this.accentColor,
    required this.text,
    this.service,
  });

  @override
  State<MessageLinkPreviews> createState() => _MessageLinkPreviewsState();
}

class _MessageLinkPreviewsState extends State<MessageLinkPreviews> {
  final Map<String, LinkPreview?> _fetched = {};
  final Set<String> _requested = {};

  LinkPreviewService get _service =>
      widget.service ?? LinkPreviewService.instance;

  List<String> _links() => extractLinks(
    body: widget.event.body,
    formattedBody: widget.event.formattedText.isEmpty
        ? null
        : widget.event.formattedText,
    max: maxLinkPreviewsPerMessage,
  );

  void _request(String url) {
    if (!_requested.add(url)) return;
    final cached = _service.hasCachedResult(url);
    if (cached) {
      _fetched[url] = _service.cached(url);
      return;
    }
    _service.fetch(url, client: widget.event.room.client).then((p) {
      if (!mounted) return;
      setState(() => _fetched[url] = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!AppSettings.linkPreviews.value) return widget.text;
    final room = widget.event.room;
    final network = linkPreviewNetworkAllowed(room);

    final embedded = embeddedPreviews(widget.event, timeline: widget.timeline);
    final byUrl = {for (final p in embedded) p.url: p};
    final previews = <LinkPreview>[];
    for (final url in _links()) {
      final known = byUrl.remove(url);
      if (known != null) {
        previews.add(known);
        continue;
      }
      if (network) {
        _request(url);
        final p = _fetched[url];
        if (p != null) previews.add(p);
      } else {
        final p = patternPreview(url);
        if (p != null) previews.add(p);
      }
    }
    // Karten zu URLs, die nicht im Text stehen (Bot-Nachrichten), hinten an.
    previews.addAll(byUrl.values);
    if (previews.isEmpty) return widget.text;

    final sole = widget.event.messageType == MessageTypes.Text
        ? soleLink(widget.event.calcUnlocalizedBody(hideReply: true))
        : null;
    final replacesText = sole != null && previews.first.url == sole;
    final shown = previews.take(maxLinkPreviewsPerMessage).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!replacesText) widget.text,
        for (final (i, p) in shown.indexed)
          Padding(
            padding: EdgeInsets.only(top: replacesText && i == 0 ? 0 : 6),
            child: LinkPreviewCard(
              key: ValueKey(p.url),
              preview: p,
              textColor: widget.textColor,
              accentColor: widget.accentColor,
              allowRemoteImages: network,
              client: room.client,
            ),
          ),
      ],
    );
  }
}
