// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'wall_clock.dart';

double _secondsBetween(DateTime from, DateTime to) =>
    to.difference(from).inMicroseconds / Duration.microsecondsPerSecond;

/// The gap from [referenceDate] to a future [date] as a phrase: "now",
/// "soon", "in N min", "in N hour(s)" or "in Nh Mm".
String untilTime(DateTime date, {required DateTime referenceDate}) {
  final seconds = _secondsBetween(referenceDate, date);
  if (seconds < 0) return 'now';
  if (seconds <= 180) return 'soon';

  final totalMinutes = seconds ~/ 60;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return minutes == 1 ? 'in 1 min' : 'in $minutes min';
  if (minutes == 0) return hours == 1 ? 'in 1 hour' : 'in $hours hours';
  return 'in ${hours}h ${minutes}m';
}

/// True when the meeting starts within the next three minutes and has not
/// started yet.
bool isMeetingImminent(DateTime date, {required DateTime referenceDate}) {
  final seconds = _secondsBetween(referenceDate, date);
  return seconds >= 0 && seconds <= 180;
}

bool meetingInProgress(DateTime start, {required DateTime referenceDate}) =>
    !start.isAfter(referenceDate);

/// True when a meeting gets the "soon/now" highlight: in progress, or about to
/// start.
bool meetingIsLive(DateTime start, {required DateTime referenceDate}) =>
    meetingInProgress(start, referenceDate: referenceDate) ||
    isMeetingImminent(start, referenceDate: referenceDate);

/// A meeting's time range in 12-hour form: "9-9:30 PM" when both ends share a
/// period, "11:30 AM-12:30 PM" when they do not. Whole hours drop ":00".
/// [includePeriod] false drops AM and PM entirely.
String meetingTimeRange(
  DateTime start,
  DateTime end, {
  bool includePeriod = true,
}) {
  final from = wallClockOf(start);
  final to = wallClockOf(end);
  final startPm = from.hour >= 12;
  final endPm = to.hour >= 12;
  final startText = _clockText(from);
  final endText = _clockText(to);
  if (!includePeriod) return '$startText-$endText';
  if (startPm == endPm) return '$startText-$endText ${endPm ? 'PM' : 'AM'}';
  return '$startText ${startPm ? 'PM' : 'AM'}-$endText ${endPm ? 'PM' : 'AM'}';
}

String _clockText(DateTime time) {
  final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return time.minute == 0
      ? '$hour'
      : '$hour:${time.minute.toString().padLeft(2, '0')}';
}
