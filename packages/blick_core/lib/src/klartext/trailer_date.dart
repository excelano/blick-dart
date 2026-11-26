// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A date in the zone a trailer is written for, formatted in English with
/// POSIX conventions.
class TrailerDate {
  final DateTime _moment;

  /// A null `timeZone` means the machine's local zone.
  TrailerDate(DateTime date, tz.Location? timeZone)
    : _moment = timeZone == null
          ? date.toLocal()
          : tz.TZDateTime.from(date, timeZone);

  /// "Jan 1, 1970"
  String get shortDate =>
      '${_months[_moment.month - 1].substring(0, 3)} ${_moment.day}, ${_moment.year}';

  /// "January 1, 1970"
  String get longDate =>
      '${_months[_moment.month - 1]} ${_moment.day}, ${_moment.year}';

  /// "3:04" and "PM", split so each trailer picks its own separator.
  (String clock, String meridiem) get time {
    final hour = _moment.hour % 12 == 0 ? 12 : _moment.hour % 12;
    final minute = _moment.minute.toString().padLeft(2, '0');
    return ('$hour:$minute', _moment.hour < 12 ? 'AM' : 'PM');
  }
}
