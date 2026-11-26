// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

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
  /// `tz.local`.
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

/// Windows zone names, as Graph reports them, mapped to IANA zones.
abstract final class WindowsTimeZone {
  /// The zone for an IANA or Windows [name], or null when neither is known.
  /// Needs the time zone database loaded, as `initializeTimeZones` does.
  static tz.Location? location(String name) {
    final locations = tz.timeZoneDatabase.locations;
    final direct = locations[name];
    if (direct != null) return direct;
    final iana = _table[name];
    return iana == null ? null : locations[iana];
  }

  static const _table = {
    'Dateline Standard Time': 'Etc/GMT+12',
    'UTC-11': 'Etc/GMT+11',
    'Hawaiian Standard Time': 'Pacific/Honolulu',
    'Alaskan Standard Time': 'America/Anchorage',
    'Pacific Standard Time (Mexico)': 'America/Tijuana',
    'Pacific Standard Time': 'America/Los_Angeles',
    'US Mountain Standard Time': 'America/Phoenix',
    'Mountain Standard Time (Mexico)': 'America/Mazatlan',
    'Mountain Standard Time': 'America/Denver',
    'Central America Standard Time': 'America/Guatemala',
    'Central Standard Time': 'America/Chicago',
    'Central Standard Time (Mexico)': 'America/Mexico_City',
    'Canada Central Standard Time': 'America/Regina',
    'SA Pacific Standard Time': 'America/Bogota',
    'Eastern Standard Time (Mexico)': 'America/Cancun',
    'Eastern Standard Time': 'America/New_York',
    'US Eastern Standard Time': 'America/Indiana/Indianapolis',
    'Venezuela Standard Time': 'America/Caracas',
    'Atlantic Standard Time': 'America/Halifax',
    'SA Western Standard Time': 'America/La_Paz',
    'Central Brazilian Standard Time': 'America/Cuiaba',
    'Pacific SA Standard Time': 'America/Santiago',
    'Newfoundland Standard Time': 'America/St_Johns',
    'E. South America Standard Time': 'America/Sao_Paulo',
    'Argentina Standard Time': 'America/Argentina/Buenos_Aires',
    'SA Eastern Standard Time': 'America/Cayenne',
    'Greenland Standard Time': 'America/Nuuk',
    'Montevideo Standard Time': 'America/Montevideo',
    'UTC-02': 'Etc/GMT+2',
    'Azores Standard Time': 'Atlantic/Azores',
    'Cape Verde Standard Time': 'Atlantic/Cape_Verde',
    'UTC': 'Etc/UTC',
    'GMT Standard Time': 'Europe/London',
    'Greenwich Standard Time': 'Africa/Abidjan',
    'Morocco Standard Time': 'Africa/Casablanca',
    'W. Europe Standard Time': 'Europe/Berlin',
    'Central Europe Standard Time': 'Europe/Budapest',
    'Romance Standard Time': 'Europe/Paris',
    'Central European Standard Time': 'Europe/Warsaw',
    'W. Central Africa Standard Time': 'Africa/Lagos',
    'GTB Standard Time': 'Europe/Bucharest',
    'Middle East Standard Time': 'Asia/Beirut',
    'Egypt Standard Time': 'Africa/Cairo',
    'E. Europe Standard Time': 'Europe/Chisinau',
    'South Africa Standard Time': 'Africa/Johannesburg',
    'FLE Standard Time': 'Europe/Kyiv',
    'Israel Standard Time': 'Asia/Jerusalem',
    'Jordan Standard Time': 'Asia/Amman',
    'Arabic Standard Time': 'Asia/Baghdad',
    'Turkey Standard Time': 'Europe/Istanbul',
    'Arab Standard Time': 'Asia/Riyadh',
    'Russian Standard Time': 'Europe/Moscow',
    'E. Africa Standard Time': 'Africa/Nairobi',
    'Iran Standard Time': 'Asia/Tehran',
    'Arabian Standard Time': 'Asia/Dubai',
    'Azerbaijan Standard Time': 'Asia/Baku',
    'Afghanistan Standard Time': 'Asia/Kabul',
    'Pakistan Standard Time': 'Asia/Karachi',
    'West Asia Standard Time': 'Asia/Tashkent',
    'India Standard Time': 'Asia/Kolkata',
    'Sri Lanka Standard Time': 'Asia/Colombo',
    'Nepal Standard Time': 'Asia/Kathmandu',
    'Central Asia Standard Time': 'Asia/Almaty',
    'Bangladesh Standard Time': 'Asia/Dhaka',
    'Myanmar Standard Time': 'Asia/Yangon',
    'SE Asia Standard Time': 'Asia/Bangkok',
    'China Standard Time': 'Asia/Shanghai',
    'Singapore Standard Time': 'Asia/Singapore',
    'Taipei Standard Time': 'Asia/Taipei',
    'W. Australia Standard Time': 'Australia/Perth',
    'Tokyo Standard Time': 'Asia/Tokyo',
    'Korea Standard Time': 'Asia/Seoul',
    'Cen. Australia Standard Time': 'Australia/Adelaide',
    'AUS Central Standard Time': 'Australia/Darwin',
    'E. Australia Standard Time': 'Australia/Brisbane',
    'AUS Eastern Standard Time': 'Australia/Sydney',
    'West Pacific Standard Time': 'Pacific/Port_Moresby',
    'Tasmania Standard Time': 'Australia/Hobart',
    'New Zealand Standard Time': 'Pacific/Auckland',
    'Fiji Standard Time': 'Pacific/Fiji',
    'Tonga Standard Time': 'Pacific/Tongatapu',
  };
}
