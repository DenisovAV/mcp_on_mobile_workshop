import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_on_mobile_workshop_app/wire/wire_log.dart';

void main() {
  test('records entries in order and notifies listeners', () {
    final log = WireLog();
    var notifications = 0;
    log.addListener(() => notifications++);

    log.record(
      WireEntry(
        direction: WireDirection.sent,
        method: 'initialize',
        body: '{"jsonrpc":"2.0"}',
        at: DateTime(2026, 8, 13),
      ),
    );

    expect(log.entries, hasLength(1));
    expect(log.entries.single.method, 'initialize');
    expect(notifications, 1);
  });

  test('keeps insertion order across several frames', () {
    final log = WireLog();
    for (final method in ['initialize', 'tools/list', 'tools/call']) {
      log.record(
        WireEntry(
          direction: WireDirection.sent,
          method: method,
          body: '{}',
          at: DateTime(2026, 8, 13),
        ),
      );
    }

    expect(log.entries.map((e) => e.method), [
      'initialize',
      'tools/list',
      'tools/call',
    ]);
  });

  test('entries is an unmodifiable view', () {
    final log = WireLog();

    expect(
      () => log.entries.add(
        WireEntry(
          direction: WireDirection.sent,
          method: 'x',
          body: '{}',
          at: DateTime(2026, 8, 13),
        ),
      ),
      throwsUnsupportedError,
    );
  });

  test('clear() empties the log and notifies', () {
    final log = WireLog()
      ..record(
        WireEntry(
          direction: WireDirection.sent,
          method: 'tools/list',
          body: '{}',
          at: DateTime(2026, 8, 13),
        ),
      );
    var notifications = 0;
    log.addListener(() => notifications++);

    log.clear();

    expect(log.entries, isEmpty);
    expect(notifications, 1);
  });
}
