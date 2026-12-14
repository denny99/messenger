import 'dart:convert';
import 'dart:io';

import 'package:fluffychat/mcp/mcp_http_server.dart';
import 'package:fluffychat/mcp/mcp_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_tool_backend.dart';

/// Echter HTTP-Durchlauf ohne App: Server auf einem freien Port, Attrappe
/// als Werkzeuge, dann initialize und tools/list wie Claude Code.
void main() {
  late McpHttpServer server;
  late int port;
  final client = HttpClient();

  setUpAll(() async {
    HttpOverrides.global = null;
    server = McpHttpServer(
      McpEndpoint(backend: FakeToolBackend(), token: () => 'tok'),
    );
    port = await server.start(port: 0);
  });

  tearDownAll(() async {
    client.close(force: true);
    await server.stop();
  });

  Future<(int, String)> send(
    String method,
    String path, {
    Object? body,
    String? token = 'tok',
  }) async {
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$port$path'),
    );
    request.headers.set('accept', 'application/json, text/event-stream');
    if (token != null) request.headers.set('authorization', 'Bearer $token');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    return (response.statusCode, await utf8.decodeStream(response));
  }

  test('initialize und tools/list über HTTP', () async {
    final (initStatus, initBody) = await send(
      'POST',
      '/mcp',
      body: {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {'protocolVersion': '2025-06-18', 'capabilities': {}},
      },
    );
    expect(initStatus, 200);
    final init = jsonDecode(initBody) as Map;
    expect(
      (init['result'] as Map)['serverInfo'],
      containsPair('name', 'messenger'),
    );

    final (notifyStatus, _) = await send(
      'POST',
      '/mcp',
      body: {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
    );
    expect(notifyStatus, 202);

    final (listStatus, listBody) = await send(
      'POST',
      '/mcp',
      body: {'jsonrpc': '2.0', 'id': 2, 'method': 'tools/list'},
    );
    expect(listStatus, 200);
    final tools = ((jsonDecode(listBody) as Map)['result'] as Map)['tools'];
    expect((tools as List).map((t) => t['name']), ['echo', 'fail']);
  });

  test('ohne Token 401, GET 405', () async {
    final (noToken, _) = await send(
      'POST',
      '/mcp',
      body: {'jsonrpc': '2.0', 'id': 1, 'method': 'ping'},
      token: null,
    );
    expect(noToken, 401);
    final (get, _) = await send('GET', '/mcp');
    expect(get, 405);
  });

  test('lauscht nur auf 127.0.0.1', () async {
    expect(server.isRunning, isTrue);
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final external = interfaces
        .expand((i) => i.addresses)
        .where((a) => !a.isLoopback)
        .firstOrNull;
    if (external == null) return;
    await expectLater(
      Socket.connect(external, port, timeout: const Duration(seconds: 2)),
      throwsA(isA<SocketException>()),
    );
  });
}
