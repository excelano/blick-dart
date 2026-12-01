// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'wall_clock.dart';

class DailyBriefMeeting {
  final String subject;
  final DateTime start;

  /// The account the meeting belongs to, when the brief spans several.
  final String? label;

  const DailyBriefMeeting({
    required this.subject,
    required this.start,
    this.label,
  });
}

/// The morning notification: what is first up, and how much is waiting.
class DailyBrief {
  final String title;
  final String body;

  const DailyBrief({required this.title, required this.body});

  /// [timeStyle] formats a meeting's start for the title.
  static DailyBrief compose({
    required List<DailyBriefMeeting> meetings,
    required int unreadEmails,
    required int unreadChats,
    required String Function(DateTime) timeStyle,
  }) {
    final sorted = [...meetings]..sort((a, b) => a.start.compareTo(b.start));
    final first = sorted.firstOrNull;
    final title = first == null
        ? 'No meetings today'
        : 'First up: ${first.subject}'
              '${first.label == null ? '' : ' (${first.label})'}'
              ' at ${timeStyle(first.start)}';
    final parts = [
      if (sorted.length > 1) '${sorted.length} meetings today',
      _count(unreadEmails, 'unread email', 'unread emails'),
      _count(unreadChats, 'unread chat', 'unread chats'),
    ];
    return DailyBrief(title: title, body: '${parts.join(', ')}.');
  }

  /// The next time after [now] that is [minuteOfDay] minutes into a day,
  /// skipping Saturday and Sunday when [weekdaysOnly]. The day is read in the
  /// zone [now] carries. Null when none falls within eight days.
  static DateTime? nextFireDate({
    required DateTime now,
    required int minuteOfDay,
    required bool weekdaysOnly,
  }) {
    final first = startOfDay(now);
    for (var offset = 0; offset < 8; offset++) {
      final fire = wallClockAt(
        first,
        first.year,
        first.month,
        first.day + offset,
        minuteOfDay ~/ 60,
        minuteOfDay % 60,
      );
      final weekend =
          fire.weekday == DateTime.saturday || fire.weekday == DateTime.sunday;
      if (fire.isAfter(now) && !(weekdaysOnly && weekend)) return fire;
    }
    return null;
  }

  static String _count(int n, String singular, String plural) =>
      n == 0 ? 'no $plural' : '$n ${n == 1 ? singular : plural}';
}
