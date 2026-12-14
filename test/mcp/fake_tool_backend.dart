import 'package:fluffychat/mcp/mcp_protocol.dart';

/// Attrappe statt Matrix-Client: ein Werkzeug „echo“, eins, das wirft.
class FakeToolBackend implements McpToolBackend {
  final calls = <String>[];

  @override
  final tools = const [
    McpTool(
      name: 'echo',
      description: 'Returns the text.',
      inputSchema: {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
        },
        'required': ['text'],
      },
    ),
    McpTool(
      name: 'fail',
      description: 'Always fails.',
      inputSchema: {'type': 'object'},
    ),
  ];

  @override
  Future<McpToolResult> callTool(
    String name,
    Map<String, Object?> arguments,
  ) async {
    calls.add(name);
    if (name == 'fail') throw const McpToolException('Room not found.');
    return McpToolResult('${arguments['text']}');
  }
}
