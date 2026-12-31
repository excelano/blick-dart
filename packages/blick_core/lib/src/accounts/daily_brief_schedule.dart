// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../inbox/inbox.dart';
import '../inbox/inbox_state.dart';
import '../inbox/notifier.dart';
import '../logic/app_time_formatting.dart';
import '../logic/daily_brief.dart';
import '../logic/wall_clock.dart';
import '../model/meeting.dart';

/// Schedules the one morning brief for its next time from every account's
/// meetings that day and unread counts, or cancels it when the setting is
/// off. [notifier] is the shared one, not an account's. A source's [label]
/// tags its meetings when the brief names the first one. A source with no
/// summary yet, or whose calendar read fails or throws (an expired sign-in
/// included), contributes nothing, unread counts too; with no source left
/// the brief is not scheduled.
Future<void> scheduleDailyBrief({
  required Notifier notifier,
  required InboxPreferences preferences,
  required List<({Inbox inbox, String? label})> sources,
  required DateTime now,
}) async {
  await notifier.cancelDailyBrief();
  if (!preferences.morningBrief) return;
  final fire = DailyBrief.nextFireDate(
    now: now,
    minuteOfDay: preferences.morningBriefMinutes,
    weekdaysOnly: preferences.morningBriefWeekdaysOnly,
  );
  if (fire == null) return;
  final day = startOfDay(fire);
  final dayEnd = wallClockAt(day, day.year, day.month, day.day + 1);
  final readings = await Future.wait([
    for (final source in sources) _read(source, fire, dayEnd),
  ]);
  final read = readings.nonNulls.toList();
  if (read.isEmpty) return;
  final brief = DailyBrief.compose(
    meetings: [for (final reading in read) ...reading.meetings],
    unreadEmails: read.fold(0, (sum, r) => sum + r.summary.totalUnreadEmails),
    unreadChats: read.fold(0, (sum, r) => sum + r.summary.chats.length),
    timeStyle: formatTimeOfDay,
  );
  await notifier.scheduleDailyBrief(
    LocalNotification(
      id: 'blick.brief.next',
      title: brief.title,
      body: brief.body,
      group: 'blick.brief',
      fireAt: fire,
      expiresAt: dayEnd,
    ),
  );
}

/// A source's unread counts and its meetings from [fire] to [dayEnd], or null
/// when it has no summary or its calendar read fails or throws, so one
/// account's expired sign-in leaves the others' brief alone.
Future<({InboxSummary summary, List<DailyBriefMeeting> meetings})?> _read(
  ({Inbox inbox, String? label}) source,
  DateTime fire,
  DateTime dayEnd,
) async {
  final summary = source.inbox.summary;
  if (summary == null) return null;
  final List<Meeting>? meetings;
  try {
    meetings = await source.inbox.meetingsBetween(fire, dayEnd);
  } on Object {
    return null;
  }
  if (meetings == null) return null;
  return (
    summary: summary,
    meetings: [
      for (final meeting in meetings)
        if (!meeting.isAllDay && !meeting.start.isBefore(fire))
          DailyBriefMeeting(
            subject: meeting.subject,
            start: meeting.start,
            label: source.label,
          ),
    ],
  );
}
