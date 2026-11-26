// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// A Gregorian calendar date, free of any time zone. Bogenzeit labels each
/// solar day with one, and computes with days counted from the Unix epoch.
class CalendarDay implements Comparable<CalendarDay> {
  final int year;
  final int month;
  final int day;

  const CalendarDay._(this.year, this.month, this.day);

  /// Null when the month or day does not exist.
  static CalendarDay? tryCreate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1) return null;
    if (day > _daysInMonth(year, month)) return null;
    return CalendarDay._(year, month, day);
  }

  /// Parses `YYYY-MM-DD`.
  static CalendarDay? tryParse(String text) {
    final parts = text.split('-');
    if (parts.length != 3 ||
        parts[0].length != 4 ||
        parts[1].length != 2 ||
        parts[2].length != 2) {
      return null;
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    return tryCreate(year, month, day);
  }

  factory CalendarDay.fromDaysSinceEpoch(int days) {
    final z = days + 719468;
    final era = (z >= 0 ? z : z - 146096) ~/ 146097;
    final doe = z - era * 146097;
    final yoe = (doe - doe ~/ 1460 + doe ~/ 36524 - doe ~/ 146096) ~/ 365;
    final doy = doe - (365 * yoe + yoe ~/ 4 - yoe ~/ 100);
    final mp = (5 * doy + 2) ~/ 153;
    final day = doy - (153 * mp + 2) ~/ 5 + 1;
    final month = mp < 10 ? mp + 3 : mp - 9;
    return CalendarDay._(yoe + era * 400 + (month <= 2 ? 1 : 0), month, day);
  }

  static bool isLeapYear(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  int get daysInYear => isLeapYear(year) ? 366 : 365;

  /// 1 for 1 January.
  int get dayOfYear =>
      daysSinceEpoch - CalendarDay._(year, 1, 1).daysSinceEpoch + 1;

  /// Days since 1970-01-01, negative before it.
  int get daysSinceEpoch {
    final y = year - (month <= 2 ? 1 : 0);
    final era = (y >= 0 ? y : y - 399) ~/ 400;
    final yoe = y - era * 400;
    final doy = (153 * (month > 2 ? month - 3 : month + 9) + 2) ~/ 5 + day - 1;
    final doe = yoe * 365 + yoe ~/ 4 - yoe ~/ 100 + doy;
    return era * 146097 + doe - 719468;
  }

  CalendarDay adding({required int days}) =>
      CalendarDay.fromDaysSinceEpoch(daysSinceEpoch + days);

  /// 00:00:00 UTC on this date.
  DateTime get midnightUtc => DateTime.fromMicrosecondsSinceEpoch(
    daysSinceEpoch * Duration.microsecondsPerDay,
    isUtc: true,
  );

  @override
  int compareTo(CalendarDay other) =>
      daysSinceEpoch.compareTo(other.daysSinceEpoch);

  bool operator <(CalendarDay other) => compareTo(other) < 0;

  bool operator <=(CalendarDay other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is CalendarDay &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  static int _daysInMonth(int year, int month) => switch (month) {
    1 || 3 || 5 || 7 || 8 || 10 || 12 => 31,
    4 || 6 || 9 || 11 => 30,
    _ => isLeapYear(year) ? 29 : 28,
  };
}

/// Instants as Bogenzeit reads them: UTC calendar dates and fractional seconds.
extension SolarInstant on DateTime {
  /// The UTC calendar date of this instant.
  CalendarDay get utcDay => CalendarDay.fromDaysSinceEpoch(
    (microsecondsSinceEpoch / Duration.microsecondsPerDay).floor(),
  );

  /// Seconds since 00:00 UTC of the instant's own date.
  double get secondsOfUtcDay =>
      (microsecondsSinceEpoch % Duration.microsecondsPerDay) /
      Duration.microsecondsPerSecond;

  /// A UTC instant [seconds] later, rounded to the microsecond.
  DateTime plusSeconds(double seconds) => DateTime.fromMicrosecondsSinceEpoch(
    microsecondsSinceEpoch + (seconds * Duration.microsecondsPerSecond).round(),
    isUtc: true,
  );

  /// Signed seconds from [other] to this instant.
  double secondsSince(DateTime other) =>
      (microsecondsSinceEpoch - other.microsecondsSinceEpoch) /
      Duration.microsecondsPerSecond;
}
