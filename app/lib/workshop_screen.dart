import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_gemma/flutter_gemma.dart' show InferenceModel;
import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';

import 'mcp.dart';
import 'model.dart';
import 'wire/wire_log.dart';
import 'wire/wire_pane.dart';

/// The workshop's single screen. Chat on top, wire pane below — the split is
/// the whole point, so nothing else competes for the projector.
class WorkshopScreen extends StatefulWidget {
  const WorkshopScreen({super.key});

  @override
  State<WorkshopScreen> createState() => WorkshopScreenState();
}

class WorkshopScreenState extends State<WorkshopScreen> {
  /// Everything the HTTP layer observed. Handed to the MCP client's transport
  /// in the live block; empty until then, which is itself the point.
  final WireLog wireLog = WireLog();

  /// The tool catalogue. Half of it is filled from local assets, half from a
  /// remote MCP server — and by the time the model reads it, the two halves are
  /// indistinguishable.
  final SkillRegistry registry = SkillRegistry();

  /// The remote MCP server. Point this at the ngrok URL before the session.
  static const String mcpUrl = String.fromEnvironment(
    'MCP_URL',
    defaultValue: 'http://localhost:3000/mcp',
  );

  bool mcpConnected = false;
  bool mcpBusy = false;

  AgentSession? session;

  /// Kept so the session can be rebuilt when the skill list changes.
  InferenceModel? _model;
  String status = '';
  bool busy = false;

  @override
  void dispose() {
    session?.close();
    closeMcpClients();
    wireLog.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (busy) return; // a double tap would build two native sessions and leak one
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
      // the intent it fires — because with the package's hyphenated
      // `create-calendar-event` the model kept passing the skill name where the
      // intent name belongs, and the executor rejected it.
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

  /// Step 2, live: connect the remote server and merge its tools into the same
  /// registry the local skill already sits in.
  Future<void> connectMcp() async {
    // The status line lives in the intro screen, which is gone once the chat is
    // up — so say it where it can actually be seen, and on the console too.
    void say(String m) {
      debugPrint('[workshop] $m');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(m)));
    }

    if (mcpBusy) return; // a double tap would open a second server session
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
      say('${remote.length} remote tools now in the same list: '
          '${remote.map((s) => s.name).join(', ')}');
    } catch (e) {
      say('MCP connect failed: $e');
    } finally {
      if (mounted) setState(() => mcpBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('MCP on Mobile')),
    floatingActionButton: session == null
        ? null
        : FloatingActionButton.extended(
            // A second tap rebuilds the session and silently discards the
            // model's conversation memory while the transcript on screen
            // stays intact — so once connected, the button is done.
            onPressed: (mcpBusy || mcpConnected) ? null : connectMcp,
            icon: Icon(
              mcpConnected ? Icons.cloud_done_outlined : Icons.cloud_outlined,
            ),
            label: Text(mcpConnected ? 'MCP connected' : 'Connect MCP'),
          ),
    body: Column(
      children: [
        Expanded(
          flex: 3,
          child: session == null ? _intro() : AgentChatView(session: session!),
        ),
        const Divider(height: 1),
        Expanded(flex: 2, child: WirePane(log: wireLog)),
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
