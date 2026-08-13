import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_gemma/flutter_gemma.dart' show InferenceModel;
import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';

import 'mcp.dart';
import 'model.dart';
import 'phone_server.dart';
import 'wire/wire_log.dart';
import 'wire/wire_pane.dart';

/// The workshop's single screen. Chat on top, wire pane below — the split is
/// the whole point, so nothing else competes for the projector.
///
/// Step 1 is the shell, and it is finished: every control the workshop uses is
/// already on screen, wired to a stub. Each later step replaces exactly one
/// stub and adds the file behind it, so the diff between any two branches is
/// only ever the connection being made — never layout noise. [build] is
/// byte-identical on all four branches.
///
///   step 2 → [start]              the model, and one local skill
///   step 3 → [connectMcp]         a remote MCP server
///   step 4 → [togglePhoneServer]  this phone becomes the server
class WorkshopScreen extends StatefulWidget {
  const WorkshopScreen({super.key});

  @override
  State<WorkshopScreen> createState() => WorkshopScreenState();
}

class WorkshopScreenState extends State<WorkshopScreen> {
  /// Everything the HTTP layer observed. The tap is installed before there is
  /// anything to tap: the pane below is empty for the whole of step 2, and that
  /// emptiness is a measurement, not an omission.
  final WireLog wireLog = WireLog();

  /// The tool catalogue. Half of it is filled from local assets, half from a
  /// remote MCP server — and by the time the model reads it, the two halves are
  /// indistinguishable.
  final SkillRegistry registry = SkillRegistry();

  /// The remote MCP server. Override at launch:
  /// `--dart-define=MCP_URL=http://<your-ip>:3000/mcp`
  static const String mcpUrl = String.fromEnvironment(
    'MCP_URL',
    defaultValue: 'http://localhost:3000/mcp',
  );

  /// The other direction of step 4: this phone answering an MCP client instead
  /// of dialling out to one. Shares [wireLog] so the same pane shows a frame
  /// *arriving* for the first time.
  late final PhoneMcpServer phoneServer = PhoneMcpServer(
    wireLog: wireLog,
    onCreateCalendarEvent: (title) {
      // Same "say it where it can be seen" rule as [say]: the audience needs to
      // see the phone react at the moment the laptop's call returns, not find
      // it three lines down in the wire pane's JSON.
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(
              'Laptop asked this phone to create a calendar event: '
              '"$title" — opening the calendar…',
            ),
          ),
        );
    },
  );

  AgentSession? session;

  /// Kept so the session can be rebuilt when the skill list changes.
  InferenceModel? _model;
  String status = '';
  bool busy = false;

  bool mcpConnected = false;
  bool mcpBusy = false;

  bool phoneServerRunning = false;
  bool phoneServerBusy = false;
  String? phoneServerUrl;

  @override
  void dispose() {
    session?.close();
    closeMcpClients();
    // Fire-and-forget, same as session?.close() above: the widget is already
    // gone, so nothing awaits this, but the socket must not outlive it.
    phoneServer.stop();
    wireLog.dispose();
    super.dispose();
  }

  /// The status line lives on the intro screen, which is gone the moment the
  /// chat is up — so say it where it can actually be seen, and on the console
  /// too, because the console is what a presenter can scroll back through.
  void say(String m) {
    debugPrint('[workshop] $m');
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Step 2: load the model, mount the agent, hand it one skill from this
  /// app's own assets.
  Future<void> start() async {
    if (busy) {
      return; // a double tap would build two native sessions and leak one
    }
    setState(() {
      busy = true;
      status = 'Loading model…';
    });
    try {
      final model = await loadOrInstallModel(
        // The install is a multi-minute, multi-gigabyte download; the callback
        // can easily outlive this widget, so it must never setState blindly.
        onProgress: (p) {
          if (!mounted) return;
          setState(() => status = 'Downloading model… $p%');
        },
      );
      // The local half of the registry: one device skill, from this app's own
      // assets. It is deliberately named `create_calendar_event` — identical to
      // the intent it fires — because with a hyphenated `create-calendar-event`
      // the model kept passing the skill name where the intent name belongs,
      // and the executor rejected it.
      final md = await rootBundle.loadString(
        'assets/skills/create_calendar_event/SKILL.md',
      );
      registry.add(parseSkillMd(md), selected: true);

      _model = model;
      final built = await AgentSession.fromModel(model, registry: registry);
      if (!mounted) {
        await built.close();
        return;
      }
      setState(() {
        session = built;
        busy = false;
        status = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        status = '$e';
      });
    }
  }

  /// Step 3: connect the remote server and merge its tools into the same
  /// registry the local skill already sits in.
  Future<void> connectMcp() async {
    if (mcpBusy) return; // a double tap would open a second server session
    if (session == null) {
      // Not just tidiness: the tool list is baked into the system prompt when
      // the session is built, so connecting first would put the handshake on
      // the wire before there is anything that could read the result.
      say('Start the agent first — the tool list is baked into the session.');
      return;
    }
    setState(() => mcpBusy = true);
    say('Connecting to $mcpUrl…');
    try {
      final remote = await connectMcpServer(mcpUrl, wireLog);
      registry.addAll(remote, selected: true);

      // The skill list is baked into the system prompt when the session is
      // built (AgentSession.fromModel calls registry.discoveryString() once).
      // Tools added afterwards are invisible to the model — it knows the
      // `run_mcp` verb exists and will invent a plausible tool name for it.
      // So the session has to be rebuilt against the new list.
      final model = _model;
      if (model != null) {
        final rebuilt = await AgentSession.fromModel(model, registry: registry);
        final old = session;
        if (!mounted) {
          await rebuilt.close();
          return;
        }
        setState(() => session = rebuilt);
        await old?.close();
      }

      if (!mounted) return;
      setState(() => mcpConnected = true);
      say(
        '${remote.length} remote tools now in the same list: '
        '${remote.map((s) => s.name).join(', ')}',
      );
    } catch (e) {
      say('MCP connect failed: $e');
    } finally {
      if (mounted) setState(() => mcpBusy = false);
    }
  }

  /// Step 4: flip whether this phone is answering an MCP client.
  ///
  /// Deliberately a toggle, unlike [connectMcp]'s one-way button — a presenter
  /// re-running the demo needs to bind and unbind the phone's own server more
  /// than once in a session.
  Future<void> togglePhoneServer() async {
    if (phoneServerBusy) return; // a double tap would race start()/stop()
    setState(() => phoneServerBusy = true);
    try {
      if (phoneServer.isRunning) {
        await phoneServer.stop();
        say('Phone MCP server stopped.');
      } else {
        await phoneServer.start();
        say(
          phoneServer.url == null
              ? 'Phone MCP server listening, but no reachable address was '
                    'found.'
              : 'Phone MCP server listening on ${phoneServer.url}',
        );
      }
    } catch (e) {
      say('Phone MCP server error: $e');
    } finally {
      if (mounted) {
        setState(() {
          phoneServerBusy = false;
          phoneServerRunning = phoneServer.isRunning;
          phoneServerUrl = phoneServer.url;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('MCP on Mobile'),
      actions: [
        // The mirror image of "Connect MCP": that button dials the phone OUT
        // to a server; this one turns the phone INTO one.
        IconButton(
          onPressed: phoneServerBusy ? null : togglePhoneServer,
          tooltip: phoneServerRunning
              ? 'Stop phone MCP server'
              : 'Start phone MCP server',
          icon: Icon(
            phoneServerRunning
                ? Icons.wifi_tethering
                : Icons.wifi_tethering_off,
          ),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      // A second tap would rebuild the session and silently discard the
      // model's conversation memory while the transcript on screen stayed
      // intact — so once connected, the button is done.
      onPressed: (mcpBusy || mcpConnected) ? null : connectMcp,
      icon: Icon(
        mcpConnected ? Icons.cloud_done_outlined : Icons.cloud_outlined,
      ),
      label: Text(mcpConnected ? 'MCP connected' : 'Connect MCP'),
    ),
    body: Column(
      children: [
        if (phoneServerRunning) _phoneServerBanner(),
        Expanded(
          flex: 3,
          child: session == null ? _intro() : AgentChatView(session: session!),
        ),
        const Divider(height: 1),
        Expanded(flex: 2, child: WirePane(log: wireLog)),
      ],
    ),
  );

  /// The URL a laptop types into `curl`. Deliberately large — read from the
  /// back of a room, exactly like the wire pane below it is.
  Widget _phoneServerBanner() => Container(
    width: double.infinity,
    color: Colors.teal.shade900,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'This phone is an MCP server:',
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
        SelectableText(
          phoneServerUrl ?? 'listening, but no reachable address was found',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    ),
  );

  Widget _intro() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(status, textAlign: TextAlign.center),
          ),
        const SizedBox(height: 12),
        if (!busy)
          FilledButton(onPressed: start, child: const Text('Start agent')),
      ],
    ),
  );
}
