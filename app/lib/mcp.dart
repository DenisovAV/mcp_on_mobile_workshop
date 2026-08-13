import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';
import 'package:http/http.dart' as http;

import 'wire/logging_http_client.dart';
import 'wire/wire_log.dart';

/// The MCP half of the workshop.
///
/// Two things happen here, and the second one is the point of the session:
///
///  1. [connectMcpServer] performs an ordinary Streamable HTTP handshake with a
///     stock server. Nothing in it is phone-specific — this is the direction in
///     which the phone was never a problem.
///
///  2. [mcpToolAsSkill] converts what the protocol returns into what the agent
///     consumes. **No such converter exists in the SDK or in the agent
///     package** — the unified skill list that the model sees is not a property
///     of MCP; it is this function.

/// Executes `run_mcp` calls. Created once so connected clients can be added to
/// it after their handshake completes.
final McpSkillExecutor mcpExecutor = McpSkillExecutor(
  // Default-deny is the package default. The workshop allows every call so the
  // demo does not stop on a dialog; say out loud that this is the wrong default
  // for a real app.
  permissionHook: (_) async => true,
);

/// Connect to [url], register the client for execution, and return its tools
/// already converted into [Skill]s ready for the registry.
///
/// [wireLog] is threaded into the HTTP client so every JSON-RPC frame of the
/// handshake lands in the wire pane — `initialize`, `notifications/initialized`
/// and `tools/list` are all visible as they happen.
Future<List<Skill>> connectMcpServer(String url, WireLog wireLog) async {
  final config = McpServerConfig(url: url);
  final client = McpClient(
    config: config,
    httpClient: LoggingHttpClient(inner: http.Client(), log: wireLog),
  );

  final McpServerConfig connected;
  try {
    connected = await client.connect();
  } catch (_) {
    // The handshake failed; nothing will ever use this client, and it owns an
    // http.Client with a live connection pool. Close it before rethrowing —
    // otherwise every failed retry on stage leaks one.
    client.close();
    rethrow;
  }
  mcpExecutor.addClient(client);

  return connected.tools.map(mcpToolAsSkill).toList();
}

/// Close every connected client. Called from the screen's dispose so a hot
/// restart does not leave sockets open against the server.
void closeMcpClients() {
  for (final c in mcpExecutor.clients) {
    c.close();
  }
}

/// Turn one [McpTool] into a [Skill] the agent can discover and run.
///
/// The agent reaches an MCP tool through the `run_mcp` verb, which carries the
/// tool name and a JSON string of arguments — so the instructions have to spell
/// that out, and the tool's own `inputSchema` has to be rendered into prose the
/// model can follow. A local skill needs none of this: it is simply called.
///
/// That asymmetry is the exhibit. Discovery looks uniform because of the line
/// below; invocation does not, and cannot.
Skill mcpToolAsSkill(McpTool tool) {
  // A server can return anything here; a malformed schema must degrade to a
  // vaguer instruction, never crash the connect.
  final rawParams = tool.inputSchema['properties'];
  final params = rawParams is Map ? rawParams : const <dynamic, dynamic>{};
  final rawRequired = tool.inputSchema['required'];
  final required = rawRequired is List
      ? rawRequired.whereType<String>().toList()
      : const <String>[];

  final buffer = StringBuffer()
    ..writeln('# ${tool.name}')
    ..writeln()
    ..writeln('## Instructions')
    ..writeln()
    ..writeln('Call the `run_mcp` tool with:')
    ..writeln()
    ..writeln('- toolName: `${tool.name}`')
    ..writeln('- input: a JSON string with these fields:');

  if (params.isNotEmpty) {
    params.forEach((key, value) {
      final spec = value is Map ? value : const {};
      final type = spec['type'] ?? 'string';
      final desc = spec['description'] ?? '';
      final need = required.contains(key) ? 'required' : 'optional';
      buffer.writeln('  - $key ($type, $need): $desc');
    });
  } else {
    buffer.writeln('  - (no fields — pass `{}`)');
  }

  buffer
    ..writeln()
    ..writeln('Call the tool immediately; do not ask follow-up questions.');

  return Skill(
    name: tool.name,
    description: tool.description,
    instructions: buffer.toString(),
    type: SkillType.mcp,
  );
}
