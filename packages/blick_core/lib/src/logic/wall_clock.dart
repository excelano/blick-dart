// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

/// The instant as wall-clock fields: a UTC value is shown in the local zone,
/// any other value keeps the zone it carries.
DateTime wallClockOf(DateTime instant) =>
    instant.isUtc ? instant.toLocal() : instant;

/// A wall-clock time in the zone [zoneOf] carries, so a date built from it
/// follows that zone's day lengths and daylight-saving changes. Day and month
/// overflow roll over.
DateTime wallClockAt(
  DateTime zoneOf,
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) {
  final zoned = wallClockOf(zoneOf);
  return zoned is tz.TZDateTime
      ? tz.TZDateTime(zoned.location, year, month, day, hour, minute)
      : DateTime(year, month, day, hour, minute);
}

DateTime startOfDay(DateTime instant) {
  final wall = wallClockOf(instant);
  return wallClockAt(wall, wall.year, wall.month, wall.day);
}
