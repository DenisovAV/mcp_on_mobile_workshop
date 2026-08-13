import 'package:flutter/material.dart';

import 'wire_log.dart';

/// Renders every JSON-RPC frame, newest last.
///
/// The centrepiece of the workshop's live block: a remote tool call fills this
/// pane with a full JSON-RPC envelope, a local one leaves it empty. Sizes are
/// deliberately large — this is read from the back of a room, not from a desk.
class WirePane extends StatelessWidget {
  const WirePane({required this.log, super.key});

  final WireLog log;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: log,
      builder: (context, _) {
        if (log.entries.isEmpty) {
          return const Center(
            child: Text(
              'nothing on the wire',
              style: TextStyle(fontSize: 20, color: Colors.white38),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: log.entries.length,
          itemBuilder: (context, i) => _Frame(entry: log.entries[i]),
        );
      },
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.entry});

  final WireEntry entry;

  @override
  Widget build(BuildContext context) {
    final outgoing = entry.direction == WireDirection.sent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${outgoing ? '→' : '←'}  ${entry.method}',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: outgoing ? Colors.lightBlueAccent : Colors.tealAccent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.body,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              height: 1.35,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}
