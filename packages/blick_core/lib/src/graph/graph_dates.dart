// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'windows_zones.dart';

final _iso8601 = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|[+-]\d{2}:\d{2})?$',
);

bool _zonesLoaded = false;

/// Parses the ISO 8601 timestamps Graph returns, with or without fractional
/// seconds, as a UTC instant. Null when the string is not a timestamp.
DateTime? parseIso8601(String value) {
  final match = _iso8601.firstMatch(value);
  if (match == null) return null;
  final wallClock = _wallClock(match);
  final offset = match.group(8);
  if (offset == null || offset == 'Z') return wallClock;
  final sign = offset.startsWith('-') ? -1 : 1;
  final hours = int.parse(offset.substring(1, 3));
  final minutes = int.parse(offset.substring(4, 6));
  return wallClock.subtract(Duration(minutes: sign * (hours * 60 + minutes)));
}

/// Parses Graph's naive event datetime plus its separate zone name (Windows or
/// IANA) as a UTC instant. An unknown zone is read as UTC; a malformed string
/// yields the current time.
DateTime parseGraphDate(String dateTime, String timeZone) {
  final match = _iso8601.firstMatch(dateTime);
  if (match == null) return DateTime.now().toUtc();
  final wallClock = _wallClock(match);
  final location = _location(timeZone);
  if (location == null) return wallClock;
  return tz.TZDateTime(
    location,
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
    wallClock.second,
    wallClock.millisecond,
    wallClock.microsecond,
  ).toUtc();
}

DateTime _wallClock(RegExpMatch match) {
  final fraction = (match.group(7) ?? '').padRight(6, '0').substring(0, 6);
  final micros = int.parse(fraction);
  return DateTime.utc(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6)!),
    micros ~/ 1000,
    micros % 1000,
  );
}

tz.Location? _location(String name) {
  if (!_zonesLoaded) {
    tzdata.initializeTimeZones();
    _zonesLoaded = true;
  }
  try {
    return tz.getLocation(windowsToIana[name] ?? name);
  } on tz.LocationNotFoundException {
    return null;
  }
}
