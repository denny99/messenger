import 'dart:convert';
import 'dart:typed_data';

import 'package:fluffychat/l10n/l10n.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

/// Messenger (GIFs): kleiner Client für die Giphy-API (Suche, Trending,
/// Herunterladen). Der API-Schlüssel liegt nur in den Account-Daten des
/// Matrix-Kontos und taucht nie in Fehlertexten oder im Log auf.
class GiphyClient {
  static const accountDataType = 'de.deltastone.giphy';
  static const rating = 'pg-13';

  final String apiKey;
  final http.Client httpClient;

  GiphyClient(this.apiKey, {http.Client? httpClient})
    : httpClient = httpClient ?? http.Client();

  /// Gespeicherter Schlüssel des Kontos, sonst `null`.
  static String? apiKeyOf(Client client) {
    final key = client.accountData[accountDataType]?.content['api_key'];
    return key is String && key.trim().isNotEmpty ? key.trim() : null;
  }

  static Future<void> saveApiKey(Client client, String key) => client
      .setAccountData(client.userID!, accountDataType, {'api_key': key.trim()});

  Uri searchUri(String query, {int limit = 30}) =>
      _uri('search', {'q': query, 'limit': '$limit', 'lang': 'de'});

  Uri trendingUri({int limit = 30}) => _uri('trending', {'limit': '$limit'});

  Uri _uri(String path, Map<String, String> params) => Uri.https(
    'api.giphy.com',
    '/v1/gifs/$path',
    {'api_key': apiKey, 'rating': rating, ...params},
  );

  Future<List<GiphyGif>> search(String query) => _list(searchUri(query));

  Future<List<GiphyGif>> trending() => _list(trendingUri());

  Future<List<GiphyGif>> _list(Uri uri) async =>
      parseGifs(utf8.decode(await _get(uri)));

  void close() => httpClient.close();

  /// Lädt das Original-GIF (zum Senden).
  Future<Uint8List> download(GiphyGif gif) => _get(Uri.parse(gif.url));

  Future<Uint8List> _get(Uri uri) async {
    final http.Response response;
    try {
      response = await httpClient.get(uri);
    } catch (_) {
      // Die Ausnahme enthält die URL mit dem Schlüssel: nicht weitergeben.
      throw const GiphyException();
    }
    if (response.statusCode != 200) {
      throw GiphyException(statusCode: response.statusCode);
    }
    return response.bodyBytes;
  }

  /// Liest die Antwort von `/search` bzw. `/trending`; GIFs ohne Original
  /// fallen weg.
  static List<GiphyGif> parseGifs(String body) {
    final data = (jsonDecode(body) as Map)['data'];
    if (data is! List) return [];
    return data.whereType<Map>().map(GiphyGif.fromGiphy).nonNulls.toList();
  }
}

/// Giphy nicht erreichbar ([statusCode] `null`) oder mit einem HTTP-Fehler.
/// Ohne URL, damit der Schlüssel nicht in Meldungen landet.
class GiphyException implements Exception {
  final int? statusCode;
  const GiphyException({this.statusCode});

  /// Der Text für die Oberfläche.
  String message(L10n l10n) {
    final statusCode = this.statusCode;
    return statusCode == null
        ? l10n.gifUnreachable
        : l10n.gifStatusError(statusCode);
  }

  @override
  String toString() => statusCode == null
      ? 'GiphyException: unreachable'
      : 'GiphyException: HTTP $statusCode';
}

/// Ein GIF: kleine Vorschau fürs Raster, Original zum Senden.
class GiphyGif {
  final String id;
  final String title;
  final String previewUrl;
  final String url;
  final int? width;
  final int? height;

  const GiphyGif({
    required this.id,
    required this.title,
    required this.previewUrl,
    required this.url,
    this.width,
    this.height,
  });

  static GiphyGif? fromGiphy(Map json) {
    final images = json['images'];
    if (images is! Map) return null;
    final original = images['original'];
    if (original is! Map || original['url'] is! String) return null;
    final preview = [
      images['fixed_width_downsampled'],
      images['downsized'],
    ].whereType<Map>().map((m) => m['url']).whereType<String>().firstOrNull;
    return GiphyGif(
      id: '${json['id']}',
      title: json['title'] is String ? json['title'] as String : '',
      previewUrl: preview ?? original['url'] as String,
      url: original['url'] as String,
      // Giphy liefert Zahlen als Strings.
      width: int.tryParse('${original['width']}'),
      height: int.tryParse('${original['height']}'),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'preview': previewUrl,
    'url': url,
    'w': width,
    'h': height,
  };

  static GiphyGif? tryDecode(String raw) {
    try {
      final json = jsonDecode(raw) as Map;
      return GiphyGif(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        previewUrl: json['preview'] as String,
        url: json['url'] as String,
        width: json['w'] as int?,
        height: json['h'] as int?,
      );
    } catch (_) {
      return null;
    }
  }
}
