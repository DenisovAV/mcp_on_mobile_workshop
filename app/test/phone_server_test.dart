import 'dart:convert';

import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mcp_on_mobile_workshop_app/phone_server.dart';
import 'package:mcp_on_mobile_workshop_app/wire/wire_log.dart';

void main() {
  group('PhoneMcpHandler dispatch (no socket)', () {
    // A default handler never touches a platform channel unless a test
    // actually calls create_calendar_event — the other two tools are pure
    // Dart, and tools/list / initialize never reach _createCalendarEvent.
    final handler = PhoneMcpHandler();

    test(
      'initialize replies with protocol version, capabilities, serverInfo',
      () async {
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': phoneMcpProtocolVersion,
            'capabilities': <String, Object?>{},
            'clientInfo': {'name': 'laptop', 'version': '1.0.0'},
          },
        });

        expect(response, isNotNull);
        expect(response!['id'], 1);
        final result = response['result'] as Map;
        expect(result['protocolVersion'], phoneMcpProtocolVersion);
        expect(result['capabilities'], {'tools': <String, Object?>{}});
        expect((result['serverInfo'] as Map)['name'], 'phone-mcp-server');
      },
    );

    test(
      'notifications/initialized returns null — no JSON-RPC reply body',
      () async {
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'method': 'notifications/initialized',
        });

        expect(response, isNull);
      },
    );

    test(
      'tools/list returns all three device tools with real input schemas',
      () async {
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/list',
        });

        final tools = ((response!['result'] as Map)['tools'] as List)
            .cast<Map>();
        expect(tools, hasLength(3));
        expect(
          tools.map((t) => t['name']),
          containsAll([
            'get_device_time',
            'get_device_info',
            'create_calendar_event',
          ]),
        );
        for (final tool in tools) {
          expect(tool['description'], isNotEmpty);
          expect(tool['inputSchema'], isA<Map>());
        }
        final calendarTool = tools.singleWhere(
          (t) => t['name'] == 'create_calendar_event',
        );
        expect((calendarTool['inputSchema'] as Map)['required'], ['title']);
      },
    );

    test(
      'tools/call get_device_time returns a non-error text result',
      () async {
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'get_device_time',
            'arguments': <String, Object?>{},
          },
        });

        final result = response!['result'] as Map;
        expect(result['isError'], false);
        final content = (result['content'] as List).single as Map;
        expect(content['type'], 'text');
        expect(content['text'], contains('Local time:'));
        expect(content['text'], contains('Timezone:'));
      },
    );

    test(
      'tools/call get_device_info returns a non-error text result',
      () async {
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'id': 4,
          'method': 'tools/call',
          'params': {
            'name': 'get_device_info',
            'arguments': <String, Object?>{},
          },
        });

        final result = response!['result'] as Map;
        expect(result['isError'], false);
        final text =
            ((result['content'] as List).single as Map)['text'] as String;
        expect(text, contains('OS:'));
        expect(text, contains('CPU cores:'));
      },
    );

    test('an unknown tool degrades to isError instead of throwing', () async {
      final response = await handler.handle({
        'jsonrpc': '2.0',
        'id': 5,
        'method': 'tools/call',
        'params': {'name': 'not_a_real_tool', 'arguments': <String, Object?>{}},
      });

      final result = response!['result'] as Map;
      expect(result['isError'], true);
    });

    test('an unknown method becomes a JSON-RPC error, not a crash', () async {
      final response = await handler.handle({
        'jsonrpc': '2.0',
        'id': 6,
        'method': 'not/a/real/method',
      });

      expect(response!['error'], isA<Map>());
      expect((response['error'] as Map)['code'], -32601);
    });

    test(
      'an unrecognised notification is silently ignored, not errored',
      () async {
        // No `id` at all — replying would itself be a protocol violation.
        final response = await handler.handle({
          'jsonrpc': '2.0',
          'method': 'notifications/something_unknown',
        });

        expect(response, isNull);
      },
    );
  });

  group(
    'PhoneMcpHandler create_calendar_event (fake intent runner — no platform channel)',
    () {
      test(
        'routes through the whitelisted native-intent path and fires the UI callback',
        () async {
          Skill? capturedSkill;
          String? capturedDataJson;
          String? calledBackTitle;

          final handler = PhoneMcpHandler(
            intentRunner: (skill, dataJson, {secret}) async {
              capturedSkill = skill;
              capturedDataJson = dataJson;
              return const TextResult(
                'Opened the calendar editor for the user to confirm.',
              );
            },
            onCreateCalendarEvent: (title) => calledBackTitle = title,
          );

          final response = await handler.handle({
            'jsonrpc': '2.0',
            'id': 7,
            'method': 'tools/call',
            'params': {
              'name': 'create_calendar_event',
              'arguments': {
                'title': 'Workshop: MCP on Mobile',
                'day_offset': 0,
                'hour': 15,
                'minute': 45,
                'duration_minutes': 85,
              },
            },
          });

          // Mirrors what AgentLoop._syntheticSkillFor / _dataFor build for a
          // native runIntent call — same intent name, same raw params JSON.
          expect(capturedSkill?.name, 'create_calendar_event');
          expect(capturedSkill?.type, SkillType.intent);
          expect(jsonDecode(capturedDataJson!), {
            'title': 'Workshop: MCP on Mobile',
            'day_offset': 0,
            'hour': 15,
            'minute': 45,
            'duration_minutes': 85,
          });
          expect(calledBackTitle, 'Workshop: MCP on Mobile');

          final result = response!['result'] as Map;
          expect(result['isError'], false);
          final text =
              ((result['content'] as List).single as Map)['text'] as String;
          expect(text, contains('Opened the calendar editor'));
        },
      );

      test(
        'surfaces a validation failure from the intent runner as isError, not a crash',
        () async {
          final handler = PhoneMcpHandler(
            intentRunner: (skill, dataJson, {secret}) async => const ErrorResult(
              'Invalid parameters for "create_calendar_event": missing required string "title".',
            ),
          );

          final response = await handler.handle({
            'jsonrpc': '2.0',
            'id': 8,
            'method': 'tools/call',
            'params': {
              'name': 'create_calendar_event',
              'arguments': <String, Object?>{},
            },
          });

          final result = response!['result'] as Map;
          expect(result['isError'], true);
          expect(
            ((result['content'] as List).single as Map)['text'],
            contains('title'),
          );
        },
      );

      test('does not fire the UI callback when the title is missing', () async {
        var called = false;
        final handler = PhoneMcpHandler(
          intentRunner: (skill, dataJson, {secret}) async =>
              const ErrorResult('missing title'),
          onCreateCalendarEvent: (_) => called = true,
        );

        await handler.handle({
          'jsonrpc': '2.0',
          'id': 9,
          'method': 'tools/call',
          'params': {
            'name': 'create_calendar_event',
            'arguments': <String, Object?>{},
          },
        });

        expect(called, isFalse);
      });
    },
  );

  group('PhoneMcpServer over a real loopback socket', () {
    test(
      'serves the full handshake and logs both directions into WireLog',
      () async {
        final wireLog = WireLog();
        final server = PhoneMcpServer(wireLog: wireLog, port: 0);
        await server.start();
        addTearDown(server.stop);
        expect(server.isRunning, isTrue);

        final base = 'http://127.0.0.1:${server.boundPort}/mcp';
        final client = http.Client();
        addTearDown(client.close);

        Future<http.Response> post(Map<String, Object?> body) => client.post(
          Uri.parse(base),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        );

        // 1. initialize
        final initResponse = await post({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'initialize',
          'params': {
            'protocolVersion': phoneMcpProtocolVersion,
            'capabilities': <String, Object?>{},
            'clientInfo': {'name': 'test-laptop', 'version': '1.0.0'},
          },
        });
        expect(initResponse.statusCode, 200);
        expect(
          initResponse.headers['content-type'],
          contains('application/json'),
        );
        final initBody = jsonDecode(initResponse.body) as Map;
        expect(
          (initBody['result'] as Map)['protocolVersion'],
          phoneMcpProtocolVersion,
        );

        // 2. notifications/initialized — 202, empty body.
        final initializedResponse = await post({
          'jsonrpc': '2.0',
          'method': 'notifications/initialized',
        });
        expect(initializedResponse.statusCode, 202);
        expect(initializedResponse.body, isEmpty);

        // 3. tools/list
        final listResponse = await post({
          'jsonrpc': '2.0',
          'id': 2,
          'method': 'tools/list',
        });
        final tools =
            (((jsonDecode(listResponse.body) as Map)['result'] as Map)['tools']
                    as List)
                .cast<Map>();
        expect(
          tools.map((t) => t['name']),
          containsAll([
            'get_device_time',
            'get_device_info',
            'create_calendar_event',
          ]),
        );

        // 4. tools/call
        final callResponse = await post({
          'jsonrpc': '2.0',
          'id': 3,
          'method': 'tools/call',
          'params': {
            'name': 'get_device_info',
            'arguments': <String, Object?>{},
          },
        });
        final callResult =
            (jsonDecode(callResponse.body) as Map)['result'] as Map;
        expect(callResult['isError'], false);

        // The whole point of this file: the pane now shows frames *arriving*,
        // not just ones the phone sent.
        final received = wireLog.entries.where(
          (e) => e.direction == WireDirection.received,
        );
        final sent = wireLog.entries.where(
          (e) => e.direction == WireDirection.sent,
        );
        expect(received.length, 4); // one per POST above
        expect(sent.length, 4); // one reply per request, including the 202
        expect(wireLog.entries.first.direction, WireDirection.received);
        expect(received.map((e) => e.method), [
          'initialize',
          'notifications/initialized',
          'tools/list',
          'tools/call',
        ]);
      },
    );

    test(
      'serves create_calendar_event over the socket with a fake intent runner',
      () async {
        final wireLog = WireLog();
        final calledTitles = <String>[];
        final server = PhoneMcpServer(
          wireLog: wireLog,
          port: 0,
          handler: PhoneMcpHandler(
            intentRunner: (skill, dataJson, {secret}) async => const TextResult(
              'Opened the calendar editor for the user to confirm.',
            ),
            onCreateCalendarEvent: calledTitles.add,
          ),
        );
        await server.start();
        addTearDown(server.stop);

        final client = http.Client();
        addTearDown(client.close);
        final response = await client.post(
          Uri.parse('http://127.0.0.1:${server.boundPort}/mcp'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'tools/call',
            'params': {
              'name': 'create_calendar_event',
              'arguments': {'title': 'Demo event'},
            },
          }),
        );

        final result = (jsonDecode(response.body) as Map)['result'] as Map;
        expect(result['isError'], false);
        expect(calledTitles, ['Demo event']);
      },
    );

    test(
      'an unparsable body gets a JSON-RPC parse error, not a crash',
      () async {
        final wireLog = WireLog();
        final server = PhoneMcpServer(wireLog: wireLog, port: 0);
        await server.start();
        addTearDown(server.stop);

        final client = http.Client();
        addTearDown(client.close);
        final response = await client.post(
          Uri.parse('http://127.0.0.1:${server.boundPort}/mcp'),
          headers: {'Content-Type': 'application/json'},
          body: 'not json at all',
        );

        expect(response.statusCode, 200);
        final body = jsonDecode(response.body) as Map;
        expect((body['error'] as Map)['code'], -32700);
      },
    );

    test('stop() closes the socket so a second start() can rebind', () async {
      final wireLog = WireLog();
      final server = PhoneMcpServer(wireLog: wireLog, port: 0);

      await server.start();
      expect(server.isRunning, isTrue);
      await server.stop();
      expect(server.isRunning, isFalse);
      expect(server.url, isNull);

      // Must not throw — the point of the guard in start()/stop().
      await server.start();
      expect(server.isRunning, isTrue);
      await server.stop();
    });
  });

  group('reachableDeviceUrl', () {
    test(
      'never throws, and returns a well-formed URL when it returns one',
      () async {
        final url = await reachableDeviceUrl(8080);
        if (url != null) {
          expect(url, startsWith('http://'));
          expect(url, endsWith(':8080/mcp'));
        }
      },
    );
  });
}
