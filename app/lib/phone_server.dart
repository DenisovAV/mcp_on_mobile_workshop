/// The phone as an MCP *server*, not a client.
///
/// `mcp.dart` is the other direction: the phone dials out to a server it does
/// not control, over a handshake nothing here duplicates. This file is the
/// mirror image — a laptop on the same Wi-Fi dials *into* the phone, and asks
/// it something only this device can do. Three things follow from that:
///
///  1. The JSON-RPC dispatch ([PhoneMcpHandler]) is (almost) a pure function
///     of an already-decoded message, kept apart from the socket so it is
///     testable without binding a port — the same seam [LoggingHttpClient]
///     borrows for the outbound side.
///  2. Every frame, inbound and outbound, is recorded into the same
///     [WireLog] the outbound MCP client already writes to. Until now the
///     wire pane has only ever shown frames the phone *sent* — this is the
///     first thing that makes it show one *arriving*.
///  3. Two of the three tools are read-only, but `create_calendar_event`
///     reuses [NativeIntentExecutor] — the same whitelisted, user-confirmed
///     native-intent path block 2 gives the *on-device* model — so a laptop's
///     `curl` can make the phone open its own calendar editor. That is the
///     thesis of the whole workshop demonstrated in one call: the phone stops
///     being only an MCP *client* and becomes a provider of a device
///     capability neither iOS nor Android exposes any other supported way to
///     reach from off-device.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';

import 'wire/wire_log.dart';

/// The MCP protocol version this server declares during `initialize`.
const String phoneMcpProtocolVersion = '2025-11-25';

/// Matches [NativeIntentExecutor.execute]'s signature — injected so tests can
/// fake the native intent without touching a real platform channel (the real
/// default opens a system UI, which no test harness can drive).
typedef IntentRunner =
    Future<SkillResult> Function(
      Skill skill,
      String dataJson, {
      String? secret,
    });

/// The JSON-RPC dispatch for the phone-hosted MCP server.
///
/// Deliberately ignorant of HTTP: [handle] takes one already-decoded
/// JSON-RPC message and returns the envelope to send back, or `null` for a
/// notification (which the transport must still acknowledge, just without a
/// JSON-RPC body — that is [PhoneMcpServer]'s job, not this class's).
class PhoneMcpHandler {
  PhoneMcpHandler({IntentRunner? intentRunner, this.onCreateCalendarEvent})
    : _runIntent = intentRunner ?? NativeIntentExecutor().execute;

  /// Runs the whitelisted `create_calendar_event` native intent. Defaults to
  /// a real [NativeIntentExecutor] (which opens the system calendar editor);
  /// overridable so a test never has to touch a plugin channel.
  final IntentRunner _runIntent;

  /// Fired the moment a valid `create_calendar_event` call arrives, with the
  /// event title, just before the native editor opens. Purely so the caller
  /// (the workshop screen) can flash something the audience connects to the
  /// laptop's `curl` — never awaited, and never allowed to block the intent.
  final void Function(String title)? onCreateCalendarEvent;

  /// The tools this server exposes, in `tools/list` shape. Each exposes
  /// something genuinely local to this device — the entire point of hosting
  /// the server *on the phone* rather than pointing at yet another laptop
  /// process.
  static const List<Map<String, Object?>> _tools = [
    {
      'name': 'get_device_time',
      'description':
          "This device's current local time, with its UTC offset. A laptop "
          "asking over the network cannot know this on its own — it only "
          "knows its own clock and its own timezone.",
      'inputSchema': {'type': 'object', 'properties': <String, Object?>{}},
    },
    {
      'name': 'get_device_info',
      'description':
          'Identifying information about this device: operating system, OS '
          'version, locale and CPU core count.',
      'inputSchema': {'type': 'object', 'properties': <String, Object?>{}},
    },
    {
      'name': 'create_calendar_event',
      'description':
          "Open this phone's native calendar event editor, pre-filled and "
          'ready for the user to confirm — a real device capability, not a '
          'read-only lookup. The event is NOT saved until the person holding '
          'the phone taps save. Only works while this app is in the '
          'foreground on the phone: opening a system editor needs a UI to '
          'bring forward, and a backgrounded app has none.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'description': 'The event title.'},
          'day_offset': {
            'type': 'integer',
            'description':
                'Days from today (0 = today, 1 = tomorrow, …). Default 0.',
          },
          'hour': {
            'type': 'integer',
            'description': 'Hour of day, 0-23. Default 9.',
          },
          'minute': {
            'type': 'integer',
            'description': 'Minute of hour, 0-59. Default 0.',
          },
          'duration_minutes': {
            'type': 'integer',
            'description': 'Event length in minutes. Default 60.',
          },
        },
        'required': ['title'],
      },
    },
  ];

  /// Dispatch one decoded JSON-RPC message.
  ///
  /// Returns the JSON-RPC envelope to serialize back to the caller, or
  /// `null` when [message] is a notification (no `id` key at all — the
  /// JSON-RPC 2.0 signal that no reply body is expected). `tools/call` is the
  /// only branch that can actually await anything (it may open a system UI),
  /// so the whole dispatch is `Future`-returning even though most branches
  /// resolve immediately.
  Future<Map<String, Object?>?> handle(Map<String, Object?> message) async {
    final method = message['method'];
    final hasId = message.containsKey('id');
    final id = message['id'];

    switch (method) {
      case 'initialize':
        return _result(id, {
          'protocolVersion': phoneMcpProtocolVersion,
          'capabilities': {'tools': <String, Object?>{}},
          'serverInfo': {'name': 'phone-mcp-server', 'version': '1.0.0'},
        });

      case 'notifications/initialized':
        // Required by the spec before normal use, and it is itself a
        // notification: no `id`, no JSON-RPC reply — only the 202 the HTTP
        // layer sends for any null return here.
        return null;

      case 'tools/list':
        return _result(id, {'tools': _tools});

      case 'tools/call':
        return _toolsCall(id, message['params']);

      default:
        // An unrecognised notification (no `id`) is simply ignored, per
        // spec — replying to something that expects no reply would itself be
        // a protocol violation. Only an unrecognised *request* becomes a
        // JSON-RPC error.
        if (!hasId) return null;
        return _error(id, -32601, 'Method not found: $method');
    }
  }

  Future<Map<String, Object?>> _toolsCall(Object? id, Object? params) async {
    final call = params is Map ? params : const <String, Object?>{};
    final name = call['name'];
    final rawArguments = call['arguments'];
    final arguments = rawArguments is Map
        ? Map<String, Object?>.from(rawArguments)
        : const <String, Object?>{};

    switch (name) {
      case 'get_device_time':
        return _result(id, _textResult(_deviceTime()));
      case 'get_device_info':
        return _result(id, _textResult(_deviceInfo()));
      case 'create_calendar_event':
        return _result(id, await _createCalendarEvent(arguments));
      default:
        // A tool-execution failure is a JSON-RPC *success* carrying
        // `isError: true` — never a JSON-RPC error — so a client (including
        // this workshop's own McpClient, were it ever pointed here) can hand
        // the model a recoverable message instead of throwing.
        return _result(id, _textResult('Unknown tool: $name', isError: true));
    }
  }

  String _deviceTime() {
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.abs().inHours.toString().padLeft(2, '0');
    final minutes = (offset.abs().inMinutes % 60).toString().padLeft(2, '0');
    return 'Local time: ${now.toIso8601String()}\n'
        'Timezone: ${now.timeZoneName} (UTC$sign$hours:$minutes)';
  }

  String _deviceInfo() {
    return 'OS: ${Platform.operatingSystem}\n'
        'OS version: ${Platform.operatingSystemVersion}\n'
        'Locale: ${Platform.localeName}\n'
        'CPU cores: ${Platform.numberOfProcessors}';
  }

  /// Route `create_calendar_event` through the same whitelisted native-intent
  /// path block 2 gives the on-device model — [NativeIntentExecutor] does its
  /// own parameter validation (title required, hour/minute/day_offset/
  /// duration_minutes range-checked) and returns a recoverable [ErrorResult]
  /// rather than throwing, so nothing here needs to duplicate that check.
  Future<Map<String, Object?>> _createCalendarEvent(
    Map<String, Object?> arguments,
  ) async {
    final title = arguments['title'];
    if (title is String && title.trim().isNotEmpty) {
      // Fire before the intent runs, not after — the audience should see the
      // phone react at the same moment the laptop's `curl` returns, not a
      // beat later once the OS editor has already finished opening.
      onCreateCalendarEvent?.call(title);
    }

    // Mirrors AgentLoop._syntheticSkillFor's runIntent case: a synthetic
    // Skill whose name IS the intent, resolved from [call.name] there and
    // hardcoded here since this handler only ever runs this one intent.
    const skill = Skill(
      name: NativeIntentExecutor.createCalendarEvent,
      description: '',
      instructions: '',
      type: SkillType.intent,
    );

    // Mirrors AgentLoop._dataFor's runIntent case: the intent's parameters,
    // JSON-encoded, with no extra wrapping.
    final result = await _runIntent(skill, jsonEncode(arguments));
    return switch (result) {
      TextResult(:final text) => _textResult(text),
      ErrorResult(:final message) => _textResult(message, isError: true),
      // A native intent handler never produces these; treat them as success
      // rather than silently dropping a result the caller can't see.
      _ => _textResult('Calendar event request completed.'),
    };
  }

  Map<String, Object?> _textResult(String text, {bool isError = false}) => {
    'content': [
      {'type': 'text', 'text': text},
    ],
    'isError': isError,
  };

  Map<String, Object?> _result(Object? id, Map<String, Object?> result) => {
    'jsonrpc': '2.0',
    'id': id,
    'result': result,
  };

  Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    'id': id,
    'error': {'code': code, 'message': message},
  };
}

/// A Streamable-HTTP MCP server bound to this device, so a laptop on the same
/// Wi-Fi can reach tools only the phone can answer — two read-only, one that
/// reaches out and opens a system UI on the device.
///
/// Deliberately minimal: no sessions, no SSE, no `Accept`/`Content-Type`
/// enforcement — a presenter's `curl` will not always get every header
/// right, and the point of the demo is the frames on screen, not protocol
/// strictness. It still speaks the JSON-RPC shapes a real MCP client
/// expects.
class PhoneMcpServer {
  PhoneMcpServer({
    required this.wireLog,
    this.port = 8080,
    PhoneMcpHandler? handler,
    void Function(String title)? onCreateCalendarEvent,
  }) : handler =
           handler ??
           PhoneMcpHandler(onCreateCalendarEvent: onCreateCalendarEvent);

  /// Where every inbound request and outbound response is recorded.
  final WireLog wireLog;

  /// The TCP port to listen on. `0` binds an ephemeral port (used by tests).
  final int port;

  /// The JSON-RPC dispatch. Injectable for tests; defaults to the real one.
  final PhoneMcpHandler handler;

  HttpServer? _server;

  /// The best guess at a reachable `http://<ip>:<port>/mcp` URL for this
  /// device, or `null` while stopped, or if [start] could not find a
  /// non-loopback IPv4 address (no Wi-Fi, airplane mode, permission denied).
  String? url;

  /// Whether the server is currently listening.
  bool get isRunning => _server != null;

  /// The actual bound port (differs from [port] when [port] is `0`), or
  /// `null` while stopped.
  int? get boundPort => _server?.port;

  /// Start listening on `0.0.0.0:[port]` and resolve this device's own
  /// reachable address into [url]. Safe to call while already running (a
  /// no-op).
  Future<void> start() async {
    if (_server != null) return;
    final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server = server;
    url = await reachableDeviceUrl(server.port);
    server.listen(_handleRequest, onError: (Object _) {});
  }

  /// Stop listening. Safe to call while already stopped, or before ever
  /// starting.
  Future<void> stop() async {
    final server = _server;
    _server = null;
    url = null;
    await server?.close(force: true);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (request.uri.path != '/mcp') {
      // A tiny reachability check a presenter can hit from a browser or
      // `curl` without constructing a JSON-RPC body — useful under time
      // pressure, before trusting the real handshake.
      if (request.method == 'GET' && request.uri.path == '/health') {
        await _writeJson(request, HttpStatus.ok, '{"ok":true}');
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    if (request.method != 'POST') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
      return;
    }

    final raw = await utf8.decoder.bind(request).join();
    wireLog.record(
      WireEntry(
        direction: WireDirection.received,
        method: _methodOf(raw),
        body: _pretty(raw),
        at: DateTime.now(),
      ),
    );

    Map<String, Object?> decoded;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) throw const FormatException('not a JSON object');
      decoded = Map<String, Object?>.from(json);
    } on FormatException {
      await _respond(request, HttpStatus.ok, {
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32700, 'message': 'Parse error'},
      });
      return;
    }

    final response = await handler.handle(decoded);
    if (response == null) {
      // A notification: the spec answer is 202 with no body.
      wireLog.record(
        WireEntry(
          direction: WireDirection.sent,
          method: '(response)',
          body: '(empty body)',
          at: DateTime.now(),
        ),
      );
      request.response.statusCode = HttpStatus.accepted;
      await request.response.close();
      return;
    }

    await _respond(request, HttpStatus.ok, response);
  }

  Future<void> _respond(
    HttpRequest request,
    int status,
    Map<String, Object?> body,
  ) async {
    final text = jsonEncode(body);
    wireLog.record(
      WireEntry(
        direction: WireDirection.sent,
        method: '(response)',
        body: _pretty(text),
        at: DateTime.now(),
      ),
    );
    await _writeJson(request, status, text);
  }

  Future<void> _writeJson(HttpRequest request, int status, String text) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(text);
    await request.response.close();
  }

  /// Pull `method` out of a JSON-RPC body for the wire pane's label. Mirrors
  /// `LoggingHttpClient._methodOf` — this is the inbound counterpart of the
  /// same pane, so the same label convention applies.
  String _methodOf(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['method'] is String) {
        return decoded['method'] as String;
      }
    } on FormatException {
      // Not JSON — fall through to the neutral label.
    }
    return '(response)';
  }

  String _pretty(String body) {
    if (body.trim().isEmpty) return '(empty body)';
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(body));
    } on FormatException {
      return body;
    }
  }
}

/// Find this device's own reachable `http://<ip>:<port>/mcp` URL by asking
/// for every non-loopback IPv4 network interface.
///
/// A phone commonly carries more than one non-loopback IPv4 interface at
/// once (Wi-Fi *and* cellular data). A laptop on the venue Wi-Fi can only
/// ever reach the Wi-Fi one, so a private LAN range (`192.168.*`, `10.*`,
/// `172.16-31.*`) is preferred over whatever else is present; if none
/// matches, the first address found is used rather than returning nothing.
Future<String?> reachableDeviceUrl(int port) async {
  List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  } on SocketException {
    // No permission to enumerate interfaces (e.g. a denied local-network
    // prompt) — the server is still listening, it just cannot announce
    // itself. The presenter falls back to reading the IP from the OS.
    return null;
  }

  final addresses = [
    for (final interface in interfaces)
      for (final address in interface.addresses)
        if (!address.isLoopback) address.address,
  ];
  if (addresses.isEmpty) return null;

  final preferred = addresses.firstWhere(
    _isPrivateLan,
    orElse: () => addresses.first,
  );
  return 'http://$preferred:$port/mcp';
}

bool _isPrivateLan(String address) {
  if (address.startsWith('192.168.') || address.startsWith('10.')) {
    return true;
  }
  if (!address.startsWith('172.')) return false;
  final octets = address.split('.');
  if (octets.length < 2) return false;
  final secondOctet = int.tryParse(octets[1]);
  return secondOctet != null && secondOctet >= 16 && secondOctet <= 31;
}
