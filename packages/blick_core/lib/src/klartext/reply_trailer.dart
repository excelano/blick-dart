// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

import 'trailer_date.dart';

class ReplyTrailer {
  ReplyTrailer._();

  /// The trailer for one quoted message: its attribution line, a blank line,
  /// then `body` with every line prefixed `> ` (empty lines become a bare `>`).
  /// An empty `body` yields just the attribution.
  static String build({
    required String body,
    required String sender,
    required DateTime? date,
    required tz.Location? timeZone,
  }) {
    final attribution = _attributionLine(sender, date, timeZone);
    if (body.isEmpty) return attribution;
    final quoted = body
        .split('\n')
        .map((line) => line.isEmpty ? '>' : '> $line')
        .join('\n');
    return '$attribution\n\n$quoted';
  }

  static String _attributionLine(
    String sender,
    DateTime? date,
    tz.Location? timeZone,
  ) {
    if (date == null) return '$sender wrote:';
    final moment = TrailerDate(date, timeZone);
    final (clock, meridiem) = moment.time;
    return 'On ${moment.shortDate}, at $clock $meridiem, $sender wrote:';
  }
}
