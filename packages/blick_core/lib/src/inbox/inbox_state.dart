// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../logic/solar_clock.dart';
import '../model/chat.dart';
import '../model/email.dart';
import 'nudge_scope.dart';

/// The unread glance: the newest unread emails, the unread chats, and the
/// server's unread total, which exceeds `emails.length` when the list is
/// capped.
class InboxSummary {
  const InboxSummary({
    required this.emails,
    required this.chats,
    required this.totalUnreadEmails,
  });

  final List<Email> emails;
  final List<ChatMessage> chats;
  final int totalUnreadEmails;
}

/// The fetch-first "mark unread" bulk actions, each tied to the control that
/// launches it so that control can show its own spinner.
enum BulkActivity { todaysChats, todaysEmails, flaggedEmails }

enum TransientKind { error, info }

/// A short banner note: an optimistic action that reverted ([TransientKind.error])
/// or a bulk action that found nothing to do ([TransientKind.info]).
class TransientMessage {
  const TransientMessage(this.text, this.kind);

  final String text;
  final TransientKind kind;

  @override
  bool operator ==(Object other) =>
      other is TransientMessage && other.text == text && other.kind == kind;

  @override
  int get hashCode => Object.hash(text, kind);
}

/// The settings the inbox acts on, as the app's Settings hold them.
class InboxPreferences {
  const InboxPreferences({
    this.meetingReminders = false,
    this.newEmailNudge = NudgeScope.defaultScope,
    this.newChatNudge = NudgeScope.defaultScope,
    this.morningBrief = false,
    this.morningBriefMinutes = defaultMorningBriefMinutes,
    this.morningBriefWeekdaysOnly = true,
    this.combinedInbox = false,
    this.offlineOutsideWorkingHours = false,
    this.solarClock,
  });

  static const defaultMorningBriefMinutes = 7 * 60 + 30;

  /// A notification one minute before each of today's meetings.
  final bool meetingReminders;
  final NudgeScope newEmailNudge;
  final NudgeScope newChatNudge;
  final bool morningBrief;

  /// Minutes after midnight the brief fires.
  final int morningBriefMinutes;
  final bool morningBriefWeekdaysOnly;

  /// Mail and chats in one list.
  final bool combinedInbox;

  /// Pin Offline outside the working hours set in Outlook.
  final bool offlineOutsideWorkingHours;

  /// The Bogenzeit clock; null when off.
  final SolarClock? solarClock;

  @override
  bool operator ==(Object other) =>
      other is InboxPreferences &&
      other.meetingReminders == meetingReminders &&
      other.newEmailNudge == newEmailNudge &&
      other.newChatNudge == newChatNudge &&
      other.morningBrief == morningBrief &&
      other.morningBriefMinutes == morningBriefMinutes &&
      other.morningBriefWeekdaysOnly == morningBriefWeekdaysOnly &&
      other.combinedInbox == combinedInbox &&
      other.offlineOutsideWorkingHours == offlineOutsideWorkingHours &&
      other.solarClock == solarClock;

  @override
  int get hashCode => Object.hash(
    meetingReminders,
    newEmailNudge,
    newChatNudge,
    morningBrief,
    morningBriefMinutes,
    morningBriefWeekdaysOnly,
    combinedInbox,
    offlineOutsideWorkingHours,
    solarClock,
  );
}
