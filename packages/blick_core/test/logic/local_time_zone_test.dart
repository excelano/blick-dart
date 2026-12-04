// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  tearDown(() => useLocalTimeZone(null));

  test('a known zone becomes the local one', () {
    expect(useLocalTimeZone('Europe/Berlin'), 'Europe/Berlin');
    expect(tz.local.name, 'Europe/Berlin');
  });

  test('a Windows zone name becomes its IANA zone', () {
    expect(useLocalTimeZone('W. Europe Standard Time'), 'Europe/Berlin');
    expect(tz.local.name, 'Europe/Berlin');
  });

  test('an unknown or missing zone falls back to UTC', () {
    expect(useLocalTimeZone('Mars/Olympus'), tz.UTC.name);
    expect(tz.local, tz.UTC);
    useLocalTimeZone('Europe/Berlin');
    expect(useLocalTimeZone(null), tz.UTC.name);
  });

  test('reading a Graph date keeps the local zone', () {
    useLocalTimeZone('America/Chicago');
    final start = parseGraphDate('2026-12-04T17:00:00.0000000', 'UTC')!;
    expect(tz.local.name, 'America/Chicago');
    expect(wallClockOf(start).hour, 11);
  });
}
