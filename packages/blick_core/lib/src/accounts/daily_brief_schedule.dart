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
/// tags its meetings when the brief names the first one. A source whose
/// calendar read fails adds no meetings; one with no summary yet adds
/// nothing, and with none the brief is not scheduled.
Future<void> scheduleDailyBrief({
  required Notifier notifier,
  required InboxPreferences preferences,
  required List<({Inbox inbox, String? label})> sources,
  required DateTime now,
}) async {
  await notifier.cancelDailyBrief();
  if (!preferences.morningBrief) return;
  final summaries = [for (final source in sources) ?source.inbox.summary];
  if (summaries.isEmpty) return;
  final fire = DailyBrief.nextFireDate(
    now: now,
    minuteOfDay: preferences.morningBriefMinutes,
    weekdaysOnly: preferences.morningBriefWeekdaysOnly,
  );
  if (fire == null) return;
  final day = startOfDay(fire);
  final dayEnd = wallClockAt(day, day.year, day.month, day.day + 1);
  final briefMeetings = <DailyBriefMeeting>[];
  for (final source in sources) {
    final meetings =
        await source.inbox.meetingsBetween(fire, dayEnd) ?? const <Meeting>[];
    briefMeetings.addAll([
      for (final meeting in meetings)
        if (!meeting.start.isBefore(fire))
          DailyBriefMeeting(
            subject: meeting.subject,
            start: meeting.start,
            label: source.label,
          ),
    ]);
  }
  final brief = DailyBrief.compose(
    meetings: briefMeetings,
    unreadEmails: summaries.fold(0, (sum, s) => sum + s.totalUnreadEmails),
    unreadChats: summaries.fold(0, (sum, s) => sum + s.chats.length),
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
