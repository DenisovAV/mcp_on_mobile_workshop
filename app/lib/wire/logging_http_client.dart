import 'dart:convert';

import 'package:http/http.dart' as http;

import 'wire_log.dart';

/// An [http.Client] that copies every request and response into a [WireLog].
///
/// This exists so the workshop can show raw JSON-RPC **without touching
/// `McpClient`**: that class already accepts an injected client for testing,
/// and we borrow the same seam. Nothing about the MCP layer changes to make
/// the frames visible.
/// Nothing in the MCP path sets one, so a venue network that accepts the
/// connection and then stalls would hang "Connect MCP" forever with no way
/// back. Every frame goes through here, so one timeout covers connect and
/// every later tool call.
const Duration _requestTimeout = Duration(seconds: 8);

class LoggingHttpClient extends http.BaseClient {
  LoggingHttpClient({required this.inner, required this.log});

  /// The real client this one delegates to.
  final http.Client inner;

  /// Where observed frames are recorded.
  final WireLog log;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = request is http.Request ? request.body : '';
    log.record(
      WireEntry(
        direction: WireDirection.sent,
        method: _methodOf(body),
        body: _pretty(body),
        at: DateTime.now(),
      ),
    );

    final streamed = await inner.send(request).timeout(_requestTimeout);

    // Buffer so the frame can be both logged and handed on intact — a
    // response stream can only be read once.
    final bytes = await streamed.stream.toBytes();
    final text = utf8.decode(bytes, allowMalformed: true);

    log.record(
      WireEntry(
        direction: WireDirection.received,
        method: _methodOf(text),
        body: _pretty(text),
        at: DateTime.now(),
      ),
    );

    return http.StreamedResponse(
      Stream.value(bytes),
      streamed.statusCode,
      contentLength: bytes.length,
      request: streamed.request,
      headers: streamed.headers,
      reasonPhrase: streamed.reasonPhrase,
      isRedirect: streamed.isRedirect,
      persistentConnection: streamed.persistentConnection,
    );
  }

  /// Pull `method` out of a JSON-RPC body. Responses carry none, and an SSE
  /// frame is not JSON at all — both fall back to a neutral label.
  String _methodOf(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['method'] is String) {
        return decoded['method'] as String;
      }
    } on FormatException {
      // Not JSON (e.g. an SSE frame) — fall through to the label.
    }
    return '(response)';
  }

  String _pretty(String body) {
    // A spec-legal empty body (e.g. the 202 answering
    // `notifications/initialized`) would otherwise render as a blank gap on the
    // projector, which reads as a broken pane rather than as a real frame.
    if (body.trim().isEmpty) return '(empty body)';
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(body));
    } on FormatException {
      return body;
    }
  }

  @override
  void close() => inner.close();
}
