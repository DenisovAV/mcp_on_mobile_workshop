import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_on_mobile_workshop_app/wire/wire_log.dart';
import 'package:mcp_on_mobile_workshop_app/wire/wire_pane.dart';

WireEntry _entry(
  String method, {
  WireDirection direction = WireDirection.sent,
  String body = '{"jsonrpc": "2.0"}',
}) => WireEntry(
  direction: direction,
  method: method,
  body: body,
  at: DateTime(2026, 8, 13),
);

void main() {
  testWidgets('states the empty case in words, not as a blank box', (
    tester,
  ) async {
    final log = WireLog();

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WirePane(log: log))),
    );

    // Load-bearing: during a local skill call the room must read this and
    // understand nothing crossed a transport — a blank pane reads as broken.
    expect(find.text('nothing on the wire'), findsOneWidget);
  });

  testWidgets('renders a recorded frame and drops the empty state', (
    tester,
  ) async {
    final log = WireLog();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WirePane(log: log))),
    );

    log.record(_entry('tools/list'));
    await tester.pump();

    expect(find.text('nothing on the wire'), findsNothing);
    expect(find.textContaining('tools/list'), findsOneWidget);
    expect(find.textContaining('jsonrpc'), findsOneWidget);
  });

  testWidgets('distinguishes sent from received', (tester) async {
    final log = WireLog();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WirePane(log: log))),
    );

    log
      ..record(_entry('initialize'))
      ..record(_entry('(response)', direction: WireDirection.received));
    await tester.pump();

    expect(find.textContaining('→'), findsOneWidget);
    expect(find.textContaining('←'), findsOneWidget);
  });
}
