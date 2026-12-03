// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// One desktop notification, its text already composed.
class LocalNotification {
  const LocalNotification({
    required this.id,
    required this.title,
    this.subtitle,
    required this.body,
    required this.group,
    this.fireAt,
    this.expiresAt,
    this.payload = const {},
  });

  /// Stable per subject (`blick.meeting.<id>`, `blick.reminder.<email id>`,
  /// ...), so scheduling the same id again replaces the earlier one.
  final String id;
  final String title;
  final String? subtitle;
  final String body;

  /// Notifications of one kind share a group: `blick.meeting`, `blick.mail`,
  /// `blick.chat`, `blick.brief`, `blick.reminder`.
  final String group;

  /// When to show it; null to show it now.
  final DateTime? fireAt;

  /// Until when a notification that could not show at [fireAt] (the machine
  /// was asleep) is still worth showing late; null for no limit.
  final DateTime? expiresAt;

  /// What a click needs to open the subject: `joinUrl` for a meeting,
  /// `chatId` for a chat, the `email*` fields for a message.
  final Map<String, String> payload;
}

/// Shows and schedules Blick's notifications on the platform. Scheduled
/// notifications live with the implementation, which fires each at its
/// [LocalNotification.fireAt].
abstract interface class Notifier {
  /// Replaces every pending meeting reminder with [reminders].
  Future<void> scheduleMeetingReminders(List<LocalNotification> reminders);

  Future<void> clearMeetingReminders();

  /// Shows [nudges] now.
  Future<void> showNewMessages(List<LocalNotification> nudges);

  /// Replaces the pending daily brief.
  Future<void> scheduleDailyBrief(LocalNotification brief);

  Future<void> cancelDailyBrief();

  /// Schedules [notification], replacing a pending one with the same id. A
  /// throw reports that it could not be set.
  Future<void> schedule(LocalNotification notification);

  Future<void> cancel(String id);

  Future<void> cancelPending(String id);

  /// Times every pending notification again from its [LocalNotification.fireAt]
  /// on the wall clock, after the clock jumped (a suspend and resume). One
  /// whose time passed shows now unless its [LocalNotification.expiresAt]
  /// passed too.
  Future<void> rearm();

  /// Drops everything pending, for sign-out.
  Future<void> cancelAll();
}
