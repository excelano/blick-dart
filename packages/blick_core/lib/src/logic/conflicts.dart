// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../model/meeting.dart';

/// Returns each of [meetings] with `hasConflict` set when it overlaps another
/// meeting. Declined meetings count on neither side: the user is not going.
/// Copies of one event, with the same id or the same non-empty `iCalUId`, do
/// not conflict with each other.
List<Meeting> markConflicts(Iterable<Meeting> meetings) {
  final pool = meetings.toList();
  return [
    for (final meeting in pool)
      meeting.copyWith(hasConflict: _overlapsAny(meeting, pool)),
  ];
}

bool _overlapsAny(Meeting meeting, List<Meeting> pool) {
  if (meeting.responseStatus == MeetingResponse.declined) return false;
  return pool.any(
    (other) =>
        other.responseStatus != MeetingResponse.declined &&
        !_sameMeeting(meeting, other) &&
        other.start.isBefore(meeting.end) &&
        meeting.start.isBefore(other.end),
  );
}

bool _sameMeeting(Meeting a, Meeting b) {
  if (a.id == b.id) return true;
  final uid = a.iCalUId;
  return uid != null && uid.isNotEmpty && uid == b.iCalUId;
}
