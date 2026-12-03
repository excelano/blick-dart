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
}
