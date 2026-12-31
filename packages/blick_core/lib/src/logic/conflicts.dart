// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../model/meeting.dart';

/// Returns each of [meetings] with `hasConflict` set when it overlaps another
/// meeting. Declined meetings count on neither side, since the user is not
/// going, and neither do all-day events.
/// Copies of one event, with the same id or the same non-empty `iCalUId`, do
/// not conflict with each other.
List<Meeting> markConflicts(Iterable<Meeting> meetings) {
  final pool = meetings.toList();
  return [
    for (final meeting in pool)
      meeting.copyWith(hasConflict: _overlapsAny(meeting, pool)),
  ];
}

bool _overlapsAny(Meeting meeting, List<Meeting> pool) =>
    pool.any((other) => meetingsOverlap(meeting, other));

/// Whether [a] and [b] conflict: both attended, neither all day, not copies of
/// one event, and sharing some time.
bool meetingsOverlap(Meeting a, Meeting b) =>
    !a.isAllDay &&
    !b.isAllDay &&
    a.responseStatus != MeetingResponse.declined &&
    b.responseStatus != MeetingResponse.declined &&
    !_sameMeeting(a, b) &&
    b.start.isBefore(a.end) &&
    a.start.isBefore(b.end);

bool _sameMeeting(Meeting a, Meeting b) {
  if (a.id == b.id) return true;
  final uid = a.iCalUId;
  return uid != null && uid.isNotEmpty && uid == b.iCalUId;
}
