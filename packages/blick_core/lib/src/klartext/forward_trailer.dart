// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

import 'trailer_date.dart';

class ForwardTrailer {
  ForwardTrailer._();

  /// The forwarded-message block: the marker, a blank line, the header (each
  /// line omitted when its field is absent), and, when `body` is non-empty, a
  /// blank line then `body` verbatim.
  static String build({
    required String body,
    required String sender,
    required DateTime? date,
    required String? subject,
    required List<String> to,
    required List<String> cc,
    required tz.Location? timeZone,
  }) {
    final lines = ['Begin forwarded message:', '', 'From: $sender'];
    if (date != null) lines.add('Date: ${_formatted(date, timeZone)}');
    if (subject != null && subject.isNotEmpty) lines.add('Subject: $subject');
    if (to.isNotEmpty) lines.add('To: ${to.join(', ')}');
    if (cc.isNotEmpty) lines.add('Cc: ${cc.join(', ')}');
    final header = lines.join('\n');
    return body.isEmpty ? header : '$header\n\n$body';
  }

  /// Apple Mail's forward-header stamp: long date and short time, with the
  /// narrow no-break space before the meridiem ("June 9, 2026 at 3:04 PM").
  static String _formatted(DateTime date, tz.Location? timeZone) {
    final moment = TrailerDate(date, timeZone);
    final (clock, meridiem) = moment.time;
    return '${moment.longDate} at $clock\u202F$meridiem';
  }
}
