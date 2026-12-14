import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mcp_protocol.dart';

/// Der HTTP-Teil des MCP-Servers: lauscht nur auf 127.0.0.1, liest den
/// Body und reicht alles an [McpEndpoint] weiter. Bewusst nur dart:io, kein
/// Paket: ein POST-Endpunkt mit JSON braucht nicht mehr.
class McpHttpServer {
  static const defaultPort = 39123;

  /// Größere Bodies weist der Server ab, Werkzeugaufrufe sind klein.
  static const maxBodyBytes = 1024 * 1024;

  final McpEndpoint endpoint;
  HttpServer? _server;

  McpHttpServer(this.endpoint);

  bool get isRunning => _server != null;

  int? get port => _server?.port;

  /// Startet den Server und gibt den Port zurück (0 = freier Port, für
  /// Tests). Wirft [SocketException], wenn der Port belegt ist.
  Future<int> start({int port = defaultPort}) async {
    if (_server != null) return _server!.port;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    server.idleTimeout = const Duration(seconds: 30);
    _server = server;
    server.listen(
      (request) => unawaited(_handle(request)),
      onError: (Object _) {},
    );
    return server.port;
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final body = await _readBody(request);
      final result = body == null
          ? McpHttpResponse.json(413, {
              'jsonrpc': '2.0',
              'id': null,
              'error': {
                'code': JsonRpcError.invalidRequest,
                'message': 'Request too large',
              },
            })
          : await endpoint.handle(
              method: request.method,
              path: request.uri.path,
              authorization: request.headers.value(
                HttpHeaders.authorizationHeader,
              ),
              origin: request.headers.value('origin'),
              body: body,
            );
      response.statusCode = result.status;
      result.headers.forEach(response.headers.set);
      if (result.body != null) response.write(result.body);
    } catch (_) {
      response.statusCode = HttpStatus.internalServerError;
    } finally {
      await response.close().catchError((_) {});
    }
  }

  /// Liest den Body als UTF-8; null, wenn er größer als [maxBodyBytes] ist.
  static Future<String?> _readBody(HttpRequest request) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      bytes.add(chunk);
      if (bytes.length > maxBodyBytes) return null;
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }
}
