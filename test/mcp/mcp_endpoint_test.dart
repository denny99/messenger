import 'dart:convert';

import 'package:fluffychat/mcp/mcp_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_tool_backend.dart';

void main() {
  const token = 'secret-token';
  late FakeToolBackend backend;
  late McpEndpoint endpoint;
  var currentToken = token;

  setUp(() {
    currentToken = token;
    backend = FakeToolBackend();
    endpoint = McpEndpoint(
      backend: backend,
      token: () => currentToken,
      serverVersion: '1.2.3',
    );
  });

  Future<McpHttpResponse> post(
    Object? message, {
    String? authorization = 'Bearer $token',
    String? origin,
    String method = 'POST',
    String path = '/mcp',
  }) => endpoint.handle(
    method: method,
    path: path,
    authorization: authorization,
    origin: origin,
    body: message is String ? message : jsonEncode(message),
  );

  Map<String, Object?> json(McpHttpResponse response) =>
      jsonDecode(response.body!) as Map<String, Object?>;

  Map<String, Object?> request(String method, [Object? params, int id = 1]) => {
    'jsonrpc': '2.0',
    'id': id,
    'method': method,
    'params': ?params,
  };

  test('initialize meldet Version, Werkzeuge und Server', () async {
    final response = await post(
      request('initialize', {
        'protocolVersion': '2025-06-18',
        'capabilities': {},
        'clientInfo': {'name': 'claude-code', 'version': '2'},
      }),
    );
    expect(response.status, 200);
    expect(response.headers['content-type'], startsWith('application/json'));
    final body = json(response);
    expect(body['id'], 1);
    final result = body['result'] as Map<String, Object?>;
    expect(result['protocolVersion'], '2025-06-18');
    expect(result['capabilities'], {'tools': {}});
    expect(result['serverInfo'], {'name': 'messenger', 'version': '1.2.3'});
  });

  test(
    'initialize mit unbekannter Version antwortet mit der eigenen',
    () async {
      final body = json(
        await post(request('initialize', {'protocolVersion': '1999-01-01'})),
      );
      expect(
        (body['result'] as Map)['protocolVersion'],
        McpEndpoint.latestProtocolVersion,
      );
    },
  );

  test('notifications/initialized: 202 ohne Inhalt', () async {
    final response = await post({
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    });
    expect(response.status, 202);
    expect(response.body, isNull);
  });

  test('ping', () async {
    final body = json(await post(request('ping', null, 7)));
    expect(body, {'jsonrpc': '2.0', 'id': 7, 'result': {}});
  });

  test('tools/list liefert Name, Beschreibung und Schema', () async {
    final body = json(await post(request('tools/list')));
    final tools = (body['result'] as Map)['tools'] as List;
    expect(tools.map((t) => t['name']), ['echo', 'fail']);
    expect(tools.first['inputSchema'], containsPair('type', 'object'));
    expect(tools.first['description'], 'Returns the text.');
  });

  test('tools/call gibt Text zurück', () async {
    final body = json(
      await post(
        request('tools/call', {
          'name': 'echo',
          'arguments': {'text': 'Hallo'},
        }),
      ),
    );
    expect(body['result'], {
      'content': [
        {'type': 'text', 'text': 'Hallo'},
      ],
      'isError': false,
    });
  });

  test(
    'Fehler im Werkzeug werden zu isError, nicht zu JSON-RPC-Fehlern',
    () async {
      final body = json(await post(request('tools/call', {'name': 'fail'})));
      final result = body['result'] as Map;
      expect(result['isError'], true);
      expect((result['content'] as List).single['text'], 'Room not found.');
    },
  );

  test('Unbekanntes Werkzeug: -32602', () async {
    final body = json(await post(request('tools/call', {'name': 'nope'})));
    expect((body['error'] as Map)['code'], JsonRpcError.invalidParams);
    expect(backend.calls, isEmpty);
  });

  test('Unbekannte Methode: -32601', () async {
    final response = await post(request('resources/list'));
    expect(response.status, 200);
    final body = json(response);
    expect(body['id'], 1);
    expect((body['error'] as Map)['code'], JsonRpcError.methodNotFound);
  });

  test('Ohne Token: 401, Werkzeug läuft nicht', () async {
    final response = await post(
      request('tools/call', {'name': 'echo'}),
      authorization: null,
    );
    expect(response.status, 401);
    expect(backend.calls, isEmpty);
  });

  test('Falscher Token: 401', () async {
    final response = await post(
      request('tools/list'),
      authorization: 'Bearer falsch',
    );
    expect(response.status, 401);
  });

  test('Neuer Token gilt sofort, der alte nicht mehr', () async {
    currentToken = 'neu';
    expect((await post(request('tools/list'))).status, 401);
    expect(
      (await post(request('tools/list'), authorization: 'Bearer neu')).status,
      200,
    );
  });

  test('Fremder Origin: 403, localhost erlaubt', () async {
    expect(
      (await post(request('ping'), origin: 'https://evil.example')).status,
      403,
    );
    expect((await post(request('ping'), origin: 'null')).status, 403);
    expect(
      (await post(request('ping'), origin: 'http://localhost:3000')).status,
      200,
    );
    expect(
      (await post(request('ping'), origin: 'http://127.0.0.1')).status,
      200,
    );
  });

  test('GET: 405, anderer Pfad: 404', () async {
    final get = await post('', method: 'GET');
    expect(get.status, 405);
    expect(get.headers['allow'], 'POST');
    expect((await post(request('ping'), path: '/')).status, 404);
  });

  test('Batch und kaputtes JSON: 400 mit JSON-RPC-Fehler', () async {
    final batch = await post([request('ping'), request('tools/list', null, 2)]);
    expect(batch.status, 400);
    expect((json(batch)['error'] as Map)['code'], JsonRpcError.invalidRequest);
    final broken = await post('{nope');
    expect(broken.status, 400);
    expect((json(broken)['error'] as Map)['code'], JsonRpcError.parseError);
  });
}
