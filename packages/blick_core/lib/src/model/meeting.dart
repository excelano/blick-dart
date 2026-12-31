// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../logic/subject_normalizer.dart';
import 'email.dart';

/// Graph's `responseStatus.response` values.
enum MeetingResponse {
  none,
  notResponded,
  organizer,
  accepted,
  tentativelyAccepted,
  declined;

  /// The case Graph names [value], or [none] for a missing or unknown name.
  static MeetingResponse fromGraph(String? value) =>
      values.asNameMap()[value] ?? none;

  /// False for events the user organizes or that have no invite relationship;
  /// Graph rejects accept and decline on those.
  bool get canRsvp => switch (this) {
    organizer || none => false,
    notResponded || accepted || tentativelyAccepted || declined => true,
  };

  /// Pill label for the answered states; null for the others.
  String? get displayLabel => switch (this) {
    accepted => 'Accepted',
    tentativelyAccepted => 'Tentative',
    declined => 'Declined',
    organizer || none || notResponded => null,
  };
}

class Meeting {
  const Meeting({
    required this.id,
    required this.subject,
    required this.organizer,
    this.organizerEmail,
    required this.start,
    required this.end,
    this.joinUrl,
    required this.responseStatus,
    required this.hasConflict,
    this.isAllDay = false,
    this.iCalUId,
  });

  /// Graph event id, which the RSVP endpoints take.
  final String id;
  final String subject;
  final String organizer;
  final String? organizerEmail;
  final DateTime start;
  final DateTime end;

  /// `onlineMeeting.joinUrl`; null when the event has no online meeting.
  final String? joinUrl;
  final MeetingResponse responseStatus;

  /// True when another attendable event today overlaps this one.
  final bool hasConflict;

  /// Whether the event spans whole days, with [start] and [end] at local
  /// midnight.
  final bool isAllDay;

  /// Hex form of the meeting's global object id, the same value an invitation
  /// message carries, so an invite joins to its event without fuzzy matching.
  final String? iCalUId;

  Meeting copyWith({MeetingResponse? responseStatus, bool? hasConflict}) =>
      Meeting(
        id: id,
        subject: subject,
        organizer: organizer,
        organizerEmail: organizerEmail,
        start: start,
        end: end,
        joinUrl: joinUrl,
        responseStatus: responseStatus ?? this.responseStatus,
        hasConflict: hasConflict ?? this.hasConflict,
        isAllDay: isAllDay,
        iCalUId: iCalUId,
      );

  /// True when [email] refers to this meeting: the normalized subjects match
  /// (also with Outlook's "Updated:" and "Cancelled:" prefixes), or, for a
  /// meeting message from the organizer, the email's subject contains this
  /// one. An email carrying a meeting start must agree with [start] within a
  /// minute; for an all-day event Graph gives it as midnight UTC on the date.
  bool matches(Email email) {
    final target = normalizedSubjectKey(subject);
    final key = normalizedSubjectKey(email.subject);
    if (target.isEmpty || key.isEmpty) return false;

    final organizerAddress = organizerEmail?.trim().toLowerCase();
    final subjectMatch =
        key == target ||
        key == 'updated: $target' ||
        key == 'cancelled: $target' ||
        (organizerAddress != null &&
            organizerAddress.isNotEmpty &&
            email.fromAddress.toLowerCase() == organizerAddress &&
            email.meetingMessageType != null &&
            key.contains(target));
    if (!subjectMatch) return false;

    final emailStart = email.meetingStart;
    if (emailStart == null) return true;
    final expected = isAllDay
        ? DateTime.utc(start.year, start.month, start.day)
        : start;
    return expected.difference(emailStart).abs() < const Duration(minutes: 1);
  }
}
