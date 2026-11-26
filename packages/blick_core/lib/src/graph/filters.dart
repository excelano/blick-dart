// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../logic/wall_clock.dart';

/// Whether a chat should appear at all: not hidden in Teams, and its last
/// activity is a real user message (not a join, leave or rename). The unread
/// triage adds the timestamp test on top; a browse of read and unread chats
/// keeps everything that passes here.
bool isDisplayableChat({
  required bool? isHidden,
  required String messageType,
  required bool hasSenderUser,
  required DateTime? sent,
}) {
  if (isHidden == true) return false;
  if (messageType.isNotEmpty && messageType != 'message') return false;
  return hasSenderUser && sent != null;
}

/// Whether a chat has unread activity: displayable, with a last message newer
/// than the user's last-read mark. A chat never opened has no mark, so any
/// message is unread, however old.
bool isUnreadChat({
  required bool? isHidden,
  required String messageType,
  required bool hasSenderUser,
  required DateTime? sent,
  required DateTime? lastRead,
}) {
  if (sent == null ||
      !isDisplayableChat(
        isHidden: isHidden,
        messageType: messageType,
        hasSenderUser: hasSenderUser,
        sent: sent,
      )) {
    return false;
  }
  return lastRead == null || sent.isAfter(lastRead);
}

/// Whether a calendar event should be shown or counted: not cancelled and not
/// declined. Applied client-side because calendarView's `$filter` support for
/// these fields is narrow.
bool isAttendableMeeting({
  required bool? isCancelled,
  required String? response,
}) => isCancelled != true && response != 'declined';

/// The `[now, start of tomorrow)` window for today's remaining meetings, in
/// the zone [now] carries.
({DateTime start, DateTime end}) todayMeetingWindow({required DateTime now}) {
  final today = startOfDay(now);
  return (
    start: now,
    end: wallClockAt(today, today.year, today.month, today.day + 1),
  );
}
