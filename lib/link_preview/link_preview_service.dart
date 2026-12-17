// Messenger: holt Link-Karten und hält sie vor.
//
// Reihenfolge je Link (siehe auch message_link_previews.dart):
// 1. Karten aus der Nachricht (Bridge, Bot, Vorschau-Dienst) – ohne Abruf.
// 1b. Forge und GitHub: der Vorschau-Dienst auf dem Server
//    (`/_matrix/provision/vorschau/v3/preview`, mit dem Matrix-Token der App).
//    Er hat die Zugänge, die das Gerät nicht hat; `{}` heißt weiter wie unten.
// 2. Das Gerät ruft die Seite ab: oEmbed, Open Graph, Twitter, JSON-LD, HTML.
// 3. Klappt das nicht (oder im Web wegen CORS): `/preview_url` des Homeservers.
// 4. Sonst eine schlichte Karte aus der Form der URL (GitHub, Forge).
//
// Ergebnisse liegen 24 h im Speicher und in einer JSON-Datei im
// App-Support-Ordner, Fehlschläge 1 h. Abfragen derselben URL laufen nur einmal.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:path_provider/path_provider.dart';

import 'card_formats.dart';
import 'link_preview_model.dart';
import 'page_metadata.dart';
import 'url_patterns.dart';

class LinkPreviewService {
  LinkPreviewService({
    http.Client? httpClient,
    this.persist = true,
    DateTime Function()? now,
  }) : _http = httpClient ?? http.Client(),
       _now = now ?? DateTime.now;

  static final LinkPreviewService instance = LinkPreviewService();

  static const maxBytes = 1024 * 1024;
  static const timeout = Duration(seconds: 8);
  static const ttl = Duration(hours: 24);
  static const failureTtl = Duration(hours: 1);
  static const maxEntries = 500;
  static const userAgent =
      'Mozilla/5.0 (compatible; Omnigram-LinkPreview/1.0; +like TwitterBot)';

  final http.Client _http;
  final DateTime Function() _now;
  final bool persist;

  final Map<String, _CacheEntry> _cache = {};
  final Map<String, Future<LinkPreview?>> _inFlight = {};
  Future<void>? _loaded;
  Timer? _saveTimer;

  /// Karte aus dem Cache, ohne zu warten (für den ersten Frame).
  LinkPreview? cached(String url) {
    final e = _cache[url];
    if (e == null || e.expired(_now())) return null;
    return e.preview;
  }

  bool hasCachedResult(String url) {
    final e = _cache[url];
    return e != null && !e.expired(_now());
  }

  /// Holt die Karte für [url]. [client] wird für den Homeserver-Rückfall
  /// gebraucht.
  Future<LinkPreview?> fetch(String url, {Client? client}) {
    return _inFlight[url] ??= _fetch(url, client).whenComplete(() {
      _inFlight.remove(url);
    });
  }

  Future<LinkPreview?> _fetch(String url, Client? client) async {
    await (_loaded ??= _load());
    if (hasCachedResult(url)) return cached(url);

    LinkPreview? preview;
    final token = client?.accessToken;
    final homeserver = client?.homeserver;
    if (token != null && homeserver != null && isPreviewServiceUrl(url)) {
      try {
        preview = await fetchFromPreviewService(
          url,
          homeserver: homeserver,
          accessToken: token,
        );
      } catch (e) {
        Logs().v('[LinkPreview] Vorschau-Dienst $url: $e');
      }
    }
    if (preview == null && !kIsWeb) {
      try {
        preview = await fetchFromPage(url);
      } catch (e) {
        Logs().v('[LinkPreview] Seite $url: $e');
      }
    }
    if (preview == null && client != null) {
      try {
        preview = await fetchFromHomeserver(url, client);
      } catch (e) {
        Logs().v('[LinkPreview] Homeserver $url: $e');
      }
    }
    // Die Muster-Karte ergänzt, was der Abruf nicht liefert (Login-Seiten).
    final pattern = patternPreview(url);
    if (pattern != null &&
        (preview == null ||
            preview.title == null ||
            _looksLikeLogin(preview))) {
      preview = pattern;
    }
    _cache[url] = _CacheEntry(preview, _now());
    _trim();
    _scheduleSave();
    return preview;
  }

  bool _looksLikeLogin(LinkPreview p) {
    final t = p.title?.toLowerCase().trim();
    return t == 'login' ||
        t == 'log in' ||
        t == 'sign in' ||
        t == 'anmelden' ||
        (t?.startsWith('sign in to ') ?? false);
  }

  /// Ruft die Seite ab und liest die Metadaten (im Isolate).
  @visibleForTesting
  Future<LinkPreview?> fetchFromPage(String url) async {
    final uri = Uri.parse(url);
    final response = await _get(uri, accept: 'text/html,application/xhtml+xml');
    if (response == null) return null;
    final (finalUri, contentType, bytes) = response;
    if (contentType.startsWith('image/')) return previewForImage(url);
    if (!contentType.contains('html')) return null;

    final html = utf8.decode(bytes, allowMalformed: true);
    final meta = await _parse(html, finalUri);

    Map<String, Object?>? oembed;
    final oembedUrl = meta.oembedUrl;
    if (oembedUrl != null) {
      try {
        final r = await _get(Uri.parse(oembedUrl), accept: 'application/json');
        if (r != null) {
          final json = jsonDecode(utf8.decode(r.$3, allowMalformed: true));
          if (json is Map) oembed = json.cast<String, Object?>();
        }
      } catch (e) {
        Logs().v('[LinkPreview] oEmbed $oembedUrl: $e');
      }
    }
    final preview = previewFromPage(
      url: url,
      pageUrl: finalUri,
      meta: meta,
      oembed: oembed,
    );
    return preview.hasContent ? preview : null;
  }

  Future<PageMetadata> _parse(String html, Uri uri) {
    // Große Seiten im Isolate parsen, damit der Verlauf nicht ruckelt.
    if (html.length < 20000) return Future.value(parsePageMetadata(html, uri));
    return compute(_parseIsolate, (html, uri));
  }

  /// GET mit Größen- und Zeitgrenze; liefert Ziel-URL, Content-Type, Bytes.
  Future<(Uri, String, Uint8List)?> _get(
    Uri uri, {
    required String accept,
  }) async {
    final request = http.Request('GET', uri)
      ..followRedirects = true
      ..maxRedirects = 5
      ..headers.addAll({
        'User-Agent': userAgent,
        'Accept': accept,
        'Accept-Language':
            '${PlatformDispatcher.instance.locale.languageCode},en;q=0.5',
      });
    final response = await _http.send(request).timeout(timeout);
    if (response.statusCode != 200) {
      unawaited(response.stream.drain<void>().catchError((_) {}));
      return null;
    }
    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.startsWith('image/')) {
      unawaited(response.stream.drain<void>().catchError((_) {}));
      return (response.request?.url ?? uri, contentType, Uint8List(0));
    }
    final builder = BytesBuilder(copy: false);
    final done = Completer<void>();
    late final StreamSubscription<List<int>> sub;
    sub = response.stream.listen(
      (chunk) {
        builder.add(chunk);
        if (builder.length >= maxBytes) {
          sub.cancel();
          if (!done.isCompleted) done.complete();
        }
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      onError: (Object e) {
        if (!done.isCompleted) done.completeError(e);
      },
      cancelOnError: true,
    );
    await done.future.timeout(timeout, onTimeout: () => sub.cancel());
    return (response.request?.url ?? uri, contentType, builder.takeBytes());
  }

  /// Fragt den Vorschau-Dienst auf dem Server nach einer Karte für [url].
  /// `null`, wenn er keine hat (`{}`); wirft bei Netz- oder Serverfehlern.
  @visibleForTesting
  Future<LinkPreview?> fetchFromPreviewService(
    String url, {
    required Uri homeserver,
    required String accessToken,
  }) async {
    final response = await _http
        .post(
          homeserver.replace(path: '/_matrix/provision/vorschau/v3/preview'),
          headers: {
            'User-Agent': userAgent,
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'url': url}),
        )
        .timeout(timeout);
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Vorschau-Dienst: HTTP ${response.statusCode}',
        response.request?.url,
      );
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map || json['cardsV2'] == null) return null;
    // Die Karte gehört zu der URL, nach der gefragt wurde.
    return previewFromCardEntry({...json.cast<String, Object?>(), 'url': url});
  }

  @visibleForTesting
  Future<LinkPreview?> fetchFromHomeserver(String url, Client client) async {
    final result = await client
        .getUrlPreviewAuthed(Uri.parse(url))
        .timeout(timeout);
    return previewFromOpenGraphJson(
      result.toJson(),
      url: url,
      source: LinkPreviewSource.homeserver,
    );
  }

  void _trim() {
    if (_cache.length <= maxEntries) return;
    final sorted = _cache.entries.toList()
      ..sort((a, b) => a.value.at.compareTo(b.value.at));
    for (final e in sorted.take(_cache.length - maxEntries)) {
      _cache.remove(e.key);
    }
  }

  // --- Datei -------------------------------------------------------------

  Future<File?> _file() async {
    if (!persist || kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/link_previews.json');
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final file = await _file();
    if (file == null || !await file.exists()) return;
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return;
      final now = _now();
      json.forEach((key, value) {
        final entry = _CacheEntry.fromJson(value);
        // Muster-Karten für Links des Vorschau-Dienstes nach jedem Start neu
        // holen: Sie stammen von einem Abruf ohne den Dienst (ältere Version,
        // Dienst nicht erreichbar).
        if (key is String &&
            isPreviewServiceUrl(key) &&
            _staleServiceEntry(entry?.preview)) {
          return;
        }
        if (key is String && entry != null && !entry.expired(now)) {
          _cache.putIfAbsent(key, () => entry);
        }
      });
    } catch (e) {
      Logs().w('[LinkPreview] Cache unlesbar', e);
    }
  }

  /// Muster-Karten und Karten des Dienstes ohne Zeilen-Symbole (ältere
  /// App-Version, die die Symbole noch nicht las).
  static bool _staleServiceEntry(LinkPreview? p) {
    if (p == null) return false;
    if (p.source == LinkPreviewSource.pattern) return true;
    return p.source == LinkPreviewSource.googleChatCard &&
        p.fields.isNotEmpty &&
        p.fields.every((f) => f.icon == null);
  }

  void _scheduleSave() {
    if (!persist) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), _save);
  }

  Future<void> _save() async {
    final file = await _file();
    if (file == null) return;
    try {
      final now = _now();
      await file.writeAsString(
        jsonEncode({
          for (final e in _cache.entries)
            if (!e.value.expired(now)) e.key: e.value.toJson(),
        }),
      );
    } catch (e) {
      Logs().w('[LinkPreview] Cache nicht gespeichert', e);
    }
  }

  /// Leert den Cache (Einstellungen, Tests).
  Future<void> clear() async {
    _cache.clear();
    final file = await _file();
    if (file != null && await file.exists()) await file.delete();
  }
}

PageMetadata _parseIsolate((String, Uri) args) =>
    parsePageMetadata(args.$1, args.$2);

class _CacheEntry {
  final LinkPreview? preview;
  final DateTime at;

  _CacheEntry(this.preview, this.at);

  /// Nichts gefunden oder nur die Muster-Karte (Rückfall, etwa weil der
  /// Vorschau-Dienst nicht erreichbar war): nach einer Stunde neu versuchen.
  bool expired(DateTime now) =>
      now.difference(at) >
      (preview == null || preview!.source == LinkPreviewSource.pattern
          ? LinkPreviewService.failureTtl
          : LinkPreviewService.ttl);

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    if (preview != null) 'preview': preview!.toJson(),
  };

  static _CacheEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = json['at'];
    if (at is! int) return null;
    return _CacheEntry(
      LinkPreview.fromJson(json['preview']),
      DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}
