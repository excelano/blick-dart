// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_core/src/graph/windows_zones.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  group('parseGraphDate', () {
    test('UTC', () {
      expect(
        parseGraphDate('2026-11-26T09:00:00.0000000', 'UTC'),
        DateTime.utc(2026, 11, 26, 9),
      );
    });

    test('a Windows zone name', () {
      expect(
        parseGraphDate('2026-11-26T09:00:00.0000000', 'Pacific Standard Time'),
        DateTime.utc(2026, 11, 26, 17),
      );
    });

    test('a Windows zone name honours daylight saving', () {
      expect(
        parseGraphDate('2026-07-01T09:00:00.0000000', 'Eastern Standard Time'),
        DateTime.utc(2026, 7, 1, 13),
      );
    });

    test('an IANA zone name', () {
      expect(
        parseGraphDate('2026-11-26T09:00:00.0000000', 'America/Chicago'),
        DateTime.utc(2026, 11, 26, 15),
      );
    });

    test('a zone from the full CLDR table', () {
      expect(
        parseGraphDate(
          '2026-11-26T09:00:00.0000000',
          'Ekaterinburg Standard Time',
        ),
        DateTime.utc(2026, 11, 26, 4),
      );
    });

    test('a malformed string is null', () {
      expect(parseGraphDate('not a date', 'UTC'), isNull);
    });

    test('every Windows zone maps to a location in the timezone database', () {
      tzdata.initializeTimeZones();
      for (final entry in windowsToIana.entries) {
        expect(
          () => tz.getLocation(entry.value),
          returnsNormally,
          reason: '\${entry.key} -> \${entry.value}',
        );
      }
    });

    test('an unknown zone falls back to UTC', () {
      expect(
        parseGraphDate('2026-11-26T09:00:00.0000000', 'Mars/Olympus'),
        DateTime.utc(2026, 11, 26, 9),
      );
    });
  });

  group('parseIso8601', () {
    test('with fractional seconds', () {
      expect(
        parseIso8601('2026-04-08T18:55:28.844Z'),
        DateTime.utc(2026, 4, 8, 18, 55, 28, 844),
      );
    });

    test('without fractional seconds', () {
      expect(
        parseIso8601('2026-04-08T18:55:51Z'),
        DateTime.utc(2026, 4, 8, 18, 55, 51),
      );
    });

    test('with an offset', () {
      expect(
        parseIso8601('2026-04-08T18:00:00+02:00'),
        DateTime.utc(2026, 4, 8, 16),
      );
    });

    test('garbage is null', () {
      expect(parseIso8601('yesterday'), isNull);
    });
  });
}
