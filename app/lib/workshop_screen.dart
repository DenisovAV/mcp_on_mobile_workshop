import 'package:flutter/material.dart';
import 'package:flutter_gemma_agent/flutter_gemma_agent.dart';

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

  /// The tool catalogue. Deliberately **empty** in the starter — filling it is
  /// what the workshop does live.
  final SkillRegistry registry = SkillRegistry();

  AgentSession? session;
  String status = '';
  bool busy = false;

  @override
  void dispose() {
    session?.close();
    wireLog.dispose();
    super.dispose();
  }

  Future<void> start() async {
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
      final built = await AgentSession.fromModel(
        model,
        registry: registry,
        supportImage: true, // required for the camera turn
      );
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('MCP on Mobile')),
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
