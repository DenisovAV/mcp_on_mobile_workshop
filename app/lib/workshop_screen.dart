import 'package:flutter/material.dart';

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

  @override
  void dispose() {
    wireLog.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('MCP on Mobile')),
    body: Column(
      children: [
        const Expanded(
          flex: 3,
          child: Center(child: Text('Model not loaded yet')),
        ),
        const Divider(height: 1),
        Expanded(flex: 2, child: WirePane(log: wireLog)),
      ],
    ),
  );
}
