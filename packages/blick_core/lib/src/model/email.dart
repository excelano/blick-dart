// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'recipient.dart';

class Email {
  const Email({
    required this.id,
    required this.subject,
    required this.from,
    required this.fromAddress,
    required this.preview,
    required this.received,
    this.isRead = false,
    this.isFlagged = false,
    this.inferenceClassification,
    this.meetingMessageType,
    this.meetingStart,
    this.meetingEnd,
    this.meetingIsAllDay = false,
    this.isMailingList = false,
    this.toRecipients = const [],
    this.ccRecipients = const [],
  });

  final String id;
  final String subject;
  final String from;
  final String fromAddress;

  /// Graph's `bodyPreview` reduced to one line of text.
  final String preview;
  final DateTime received;
  final bool isRead;
  final bool isFlagged;

  /// Graph's `inferenceClassification`: `focused` or `other`.
  final String? inferenceClassification;

  /// An event message's `meetingMessageType`, such as `meetingRequest`; null
  /// for other mail.
  final String? meetingMessageType;

  /// Start and end of the meeting an invitation refers to, read from
  /// `eventMessage.startDateTime` and `endDateTime`.
  final DateTime? meetingStart;
  final DateTime? meetingEnd;
  final bool meetingIsAllDay;

  /// True when the message carries a `List-Unsubscribe` header.
  final bool isMailingList;
  final List<Recipient> toRecipients;
  final List<Recipient> ccRecipients;

  /// The cancellation and RSVP-response types that pile up after an invite;
  /// `meetingRequest` is excluded because the invite is still actionable.
  static const meetingNoticeMessageTypes = {
    'meetingCancelled',
    'meetingAccepted',
    'meetingTentativelyAccepted',
    'meetingDeclined',
  };

  bool get isMeetingNotice =>
      meetingNoticeMessageTypes.contains(meetingMessageType);

  /// True for an original invitation, not an update or a cancellation.
  bool get isInvite => meetingMessageType == 'meetingRequest';

  /// A copy with the given fields replaced. Graph re-creates a message on
  /// every move, so a moved row follows it with a new [id].
  Email copyWith({String? id, bool? isRead, bool? isFlagged}) => Email(
    id: id ?? this.id,
    subject: subject,
    from: from,
    fromAddress: fromAddress,
    preview: preview,
    received: received,
    isRead: isRead ?? this.isRead,
    isFlagged: isFlagged ?? this.isFlagged,
    inferenceClassification: inferenceClassification,
    meetingMessageType: meetingMessageType,
    meetingStart: meetingStart,
    meetingEnd: meetingEnd,
    meetingIsAllDay: meetingIsAllDay,
    isMailingList: isMailingList,
    toRecipients: toRecipients,
    ccRecipients: ccRecipients,
  );
}
