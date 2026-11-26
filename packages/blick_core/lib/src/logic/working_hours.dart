// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

import '../graph/windows_zones.dart';

/// The mailbox's working hours. [weekdays] numbers Sunday as 1 through
/// Saturday as 7. A window whose end is before its start runs overnight.
class WorkingHours {
  final Set<int> weekdays;
  final int startMinute;
  final int endMinute;
  final tz.Location timeZone;

  const WorkingHours({
    required this.weekdays,
    required this.startMinute,
    required this.endMinute,
    required this.timeZone,
  });

  /// Reads Graph's working-hours shape: lowercase day names and `HH:mm:ss`
  /// times. Null when no day is recognised or a time is malformed or the
  /// window is empty. An unknown zone falls back to [fallback], or to
  /// `tz.local` (UTC until the app calls `tz.setLocalLocation`).
  static WorkingHours? fromGraph({
    required List<String> graphDays,
    required String startTime,
    required String endTime,
    String? windowsTimeZone,
    tz.Location? fallback,
  }) {
    const names = [
      'sunday',
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
    ];
    final days = {
      for (final day in graphDays)
        if (names.contains(day.toLowerCase()))
          names.indexOf(day.toLowerCase()) + 1,
    };
    final start = _minuteOf(startTime);
    final end = _minuteOf(endTime);
    if (days.isEmpty || start == null || end == null || start == end) {
      return null;
    }
    final zone = windowsTimeZone == null
        ? null
        : WindowsTimeZone.location(windowsTimeZone);
    return WorkingHours(
      weekdays: days,
      startMinute: start,
      endMinute: end,
      timeZone: zone ?? fallback ?? tz.local,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WorkingHours &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute &&
      other.timeZone == timeZone &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.containsAll(weekdays);

  @override
  int get hashCode => Object.hash(
    startMinute,
    endMinute,
    timeZone,
    Object.hashAllUnordered(weekdays),
  );

  bool contains(DateTime date) {
    final local = tz.TZDateTime.from(date, timeZone);
    final weekday = local.weekday % 7 + 1;
    final now = local.hour * 60 + local.minute;
    if (startMinute < endMinute) {
      return weekdays.contains(weekday) &&
          now >= startMinute &&
          now < endMinute;
    }
    final previous = weekday == 1 ? 7 : weekday - 1;
    return (weekdays.contains(weekday) && now >= startMinute) ||
        (weekdays.contains(previous) && now < endMinute);
  }

  /// "Mon, Tue, 8:00–17:00", the week starting on [firstWeekday] (Sunday is 1).
  String summary({int firstWeekday = 1}) {
    const symbols = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final ordered = [
      for (var i = 1; i <= 7; i++) (i + firstWeekday - 2) % 7 + 1,
    ].where(weekdays.contains);
    final days = ordered.map((day) => symbols[day - 1]).join(', ');
    return '$days, ${_timeText(startMinute)}–${_timeText(endMinute)}';
  }

  static String _timeText(int minute) =>
      '${minute ~/ 60}:${(minute % 60).toString().padLeft(2, '0')}';

  static int? _minuteOf(String time) {
    final parts = time.split(':').where((part) => part.isNotEmpty).toList();
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour >= 24 || minute < 0 || minute >= 60) return null;
    return hour * 60 + minute;
  }
}

/// Resolves the zone names Graph reports, Windows or IANA.
abstract final class WindowsTimeZone {
  /// The zone for an IANA or Windows [name], or null when neither is known.
  /// Needs the time zone database loaded, as `initializeTimeZones` does.
  static tz.Location? location(String name) {
    final locations = tz.timeZoneDatabase.locations;
    final direct = locations[name];
    if (direct != null) return direct;
    final iana = windowsToIana[name];
    return iana == null ? null : locations[iana];
  }
}
