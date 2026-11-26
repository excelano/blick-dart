// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'solar_clock.dart';
import 'wall_clock.dart';

/// How long ago [date] was: solar when a clock is set and the date is within a
/// day, otherwise "just now", "N min ago", "N hours ago", "yesterday" or
/// "N days ago".
String relativeTime(
  DateTime date, {
  required DateTime now,
  required SolarClock? clock,
}) {
  final seconds =
      now.difference(date).inMicroseconds / Duration.microsecondsPerSecond;
  if (seconds >= 60 && seconds < 86400 && clock != null) {
    return clock.elapsed(since: date, now: now);
  }
  if (seconds < 60) return 'just now';
  if (seconds < 3600) {
    final minutes = seconds ~/ 60;
    return minutes == 1 ? '1 min ago' : '$minutes min ago';
  }
  if (seconds < 86400) {
    final hours = seconds ~/ 3600;
    return hours == 1 ? '1 hour ago' : '$hours hours ago';
  }
  final days = seconds ~/ 86400;
  return days == 1 ? 'yesterday' : '$days days ago';
}

/// Time of day without a date: "2:00 PM", or "14:00" when [use24Hour].
String formatTimeOfDay(DateTime date, {bool use24Hour = false}) {
  final time = wallClockOf(date);
  final minute = time.minute.toString().padLeft(2, '0');
  if (use24Hour) return '${time.hour.toString().padLeft(2, '0')}:$minute';
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour:$minute ${time.hour >= 12 ? 'PM' : 'AM'}';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Date and time of day with Today and Tomorrow for the near cases:
/// "Today at 3:00 PM", "Tomorrow at 9:30 AM", "May 26 at 2:00 PM".
String formatMeetingTime(
  DateTime date, {
  required DateTime now,
  bool use24Hour = false,
}) {
  final day = wallClockOf(date);
  final today = startOfDay(now);
  final tomorrow = wallClockAt(today, today.year, today.month, today.day + 1);
  final time = formatTimeOfDay(day, use24Hour: use24Hour);
  if (_sameDay(day, today)) return 'Today at $time';
  if (_sameDay(day, tomorrow)) return 'Tomorrow at $time';
  return '${_months[day.month - 1]} ${day.day} at $time';
}

/// [formatMeetingTime] for the start, then an en dash and the end's time of
/// day. A meeting crossing midnight shows no date for its end.
String formatMeetingTimeRange(
  DateTime start,
  DateTime end, {
  required DateTime now,
  bool use24Hour = false,
}) =>
    '${formatMeetingTime(start, now: now, use24Hour: use24Hour)} – '
    '${formatTimeOfDay(end, use24Hour: use24Hour)}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// [text] on one line, cut to [maxLength] characters with an ellipsis.
String truncate(String text, {required int maxLength}) {
  final cleaned = text.replaceAll('\n', ' ').replaceAll('\r', '');
  final runes = cleaned.runes.toList();
  if (runes.length <= maxLength) return cleaned;
  return '${String.fromCharCodes(runes.take(maxLength - 1))}…';
}
