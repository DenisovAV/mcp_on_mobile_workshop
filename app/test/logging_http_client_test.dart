import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mcp_on_mobile_workshop_app/wire/logging_http_client.dart';
import 'package:mcp_on_mobile_workshop_app/wire/wire_log.dart';

void main() {
  test('records both the request and the response', () async {
    final log = WireLog();
    final inner = MockClient(
      (request) async =>
          http.Response('{"jsonrpc":"2.0","id":1,"result":{}}', 200),
    );
    final client = LoggingHttpClient(inner: inner, log: log);

    await client.post(
      Uri.parse('http://example.test/mcp'),
      body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'}),
    );

    expect(log.entries, hasLength(2));
    expect(log.entries.first.direction, WireDirection.sent);
    expect(log.entries.first.method, 'tools/list');
    expect(log.entries.last.direction, WireDirection.received);
  });

  test('hands the response body on intact after logging it', () async {
    final log = WireLog();
    const payload = '{"jsonrpc":"2.0","id":7,"result":{"tools":[]}}';
    final inner = MockClient((request) async => http.Response(payload, 200));
    final client = LoggingHttpClient(inner: inner, log: log);

    final response = await client.post(
      Uri.parse('http://example.test/mcp'),
      body: '{"jsonrpc":"2.0","id":7,"method":"tools/list"}',
    );

    // The wrapper buffers the stream to log it; the caller must still see it.
    expect(response.statusCode, 200);
    expect(jsonDecode(response.body)['id'], 7);
  });

  test('labels a response frame that carries no method', () async {
    final log = WireLog();
    final inner = MockClient(
      (request) async => http.Response('{"jsonrpc":"2.0","id":1}', 200),
    );
    final client = LoggingHttpClient(inner: inner, log: log);

    await client.post(
      Uri.parse('http://example.test/mcp'),
      body: '{"jsonrpc":"2.0","id":1,"method":"initialize"}',
    );

    expect(log.entries.last.method, '(response)');
  });

  test('labels an empty body instead of rendering a blank frame', () async {
    final log = WireLog();
    final inner = MockClient((request) async => http.Response('', 202));
    final client = LoggingHttpClient(inner: inner, log: log);

    await client.post(
      Uri.parse('http://example.test/mcp'),
      body: '{"jsonrpc":"2.0","method":"notifications/initialized"}',
    );

    // A 202 with no body is spec-legal; on a projector a blank gap reads as a
    // broken pane rather than as a real frame.
    expect(log.entries.last.body, '(empty body)');
  });

  test('survives a non-JSON body such as an SSE frame', () async {
    final log = WireLog();
    final inner = MockClient(
      (request) async => http.Response(
        'event: message\ndata: {"jsonrpc":"2.0","id":1}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      ),
    );
    final client = LoggingHttpClient(inner: inner, log: log);

    await client.post(
      Uri.parse('http://example.test/mcp'),
      body: '{"jsonrpc":"2.0","id":1,"method":"tools/call"}',
    );

    expect(log.entries, hasLength(2));
    expect(log.entries.last.method, '(response)');
    expect(log.entries.last.body, contains('event: message'));
  });
}
