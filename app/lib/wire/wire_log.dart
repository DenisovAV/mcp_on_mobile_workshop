import 'package:flutter/foundation.dart';

/// Which way a frame travelled.
enum WireDirection { sent, received }

/// One JSON-RPC frame observed on the wire.
@immutable
class WireEntry {
  const WireEntry({
    required this.direction,
    required this.method,
    required this.body,
    required this.at,
  });

  final WireDirection direction;

  /// The JSON-RPC method, or `(response)` for a frame that carries none.
  final String method;

  /// The raw body, shown verbatim — that is the entire point of the pane.
  final String body;

  final DateTime at;
}

/// The sink the wire pane renders.
///
/// Nothing writes here except the HTTP layer, which is exactly why a local
/// skill call leaves it empty: an in-process tool never crosses a transport,
/// so there is nothing to record.
class WireLog extends ChangeNotifier {
  final _entries = <WireEntry>[];

  List<WireEntry> get entries => List.unmodifiable(_entries);

  void record(WireEntry entry) {
    _entries.add(entry);
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
