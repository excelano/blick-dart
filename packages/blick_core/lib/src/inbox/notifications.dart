// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _NotificationActions on _InboxCore, _MailActions {
  /// Reschedules a reminder one minute before each of today's meetings, or
  /// clears them when the setting is off.
  Future<void> _rescheduleMeetingReminders() async {
    if (!_preferences.meetingReminders || _summary == null) {
      await _notify(_notifier.clearMeetingReminders);
      return;
    }
    final now = _now();
    final reminders = [
      for (final meeting in _meetings.todayMeetings)
        if (meeting.start.subtract(const Duration(minutes: 1)).isAfter(now))
          LocalNotification(
            id: 'blick.meeting.${meeting.id}',
            title: meeting.subject,
            body: 'Starts in 1 minute',
            group: 'blick.meeting',
            fireAt: meeting.start.subtract(const Duration(minutes: 1)),
            expiresAt: meeting.start,
            payload: {'joinUrl': ?meeting.joinUrl},
          ),
    ];
    await _notify(() => _notifier.scheduleMeetingReminders(reminders));
  }

  /// Schedules the morning brief for its next time, from that day's meetings
  /// and the current unread counts, or cancels it when the setting is off.
  Future<void> rescheduleDailyBrief() async {
    await _notify(_notifier.cancelDailyBrief);
    final summary = _summary;
    if (!_preferences.morningBrief || summary == null) return;
    final fire = DailyBrief.nextFireDate(
      now: _now(),
      minuteOfDay: _preferences.morningBriefMinutes,
      weekdaysOnly: _preferences.morningBriefWeekdaysOnly,
    );
    if (fire == null) return;
    final day = startOfDay(fire);
    final dayEnd = wallClockAt(day, day.year, day.month, day.day + 1);
    final List<Meeting> meetings;
    try {
      meetings = await _graph.eventsInRange(fire, dayEnd);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return;
    }
    final brief = DailyBrief.compose(
      meetings: [
        for (final meeting in meetings)
          if (!meeting.start.isBefore(fire))
            DailyBriefMeeting(subject: meeting.subject, start: meeting.start),
      ],
      unreadEmails: summary.totalUnreadEmails,
      unreadChats: summary.chats.length,
      timeStyle: formatTimeOfDay,
    );
    await _notify(
      () => _notifier.scheduleDailyBrief(
        LocalNotification(
          id: 'blick.brief.next',
          title: brief.title,
          body: brief.body,
          group: 'blick.brief',
          fireAt: fire,
          expiresAt: dayEnd,
        ),
      ),
    );
  }

  /// Advances the seen ledger with what this refresh fetched, then nudges for
  /// what is new and in scope. The ledger advances even while the window has
  /// focus, so a message seen there never nudges later. A channel whose
  /// fetch failed passes null and keeps its ledger.
  Future<void> _nudgeNewMessages({
    required List<Email>? emails,
    required List<ChatMessage>? chats,
  }) async {
    final result = await _tracker.record(
      emailIds: emails?.map((e) => e.id).toList(),
      chatKeys: chats?.map(_chatKey).nonNulls.toList(),
    );
    if (_isWindowFocused()) return;
    final newEmailIds = result.newEmailIds.toSet();
    final newChatKeys = result.newChatKeys.toSet();
    final nudges = [
      for (final email in emails ?? const <Email>[])
        if (newEmailIds.contains(email.id) &&
            _qualifies(_preferences.newEmailNudge, starred: isStarred(email)))
          LocalNotification(
            id: 'blick.message.mail.${email.id}',
            title: email.from,
            subtitle: email.subject,
            body: email.preview,
            group: 'blick.mail',
            payload: _emailPayload(email),
          ),
      for (final chat in chats ?? const <ChatMessage>[])
        if (_chatKey(chat) case final key?
            when newChatKeys.contains(key) &&
                _qualifies(
                  _preferences.newChatNudge,
                  starred: isStarredName(chat.from),
                ))
          LocalNotification(
            id: 'blick.message.chat.$key',
            title: chat.from,
            subtitle: chat.topic.isEmpty ? null : chat.topic,
            body: chat.preview,
            group: 'blick.chat',
            payload: {'chatId': ?chat.chatId},
          ),
    ];
    if (nudges.isEmpty) return;
    await _notify(() => _notifier.showNewMessages(nudges));
  }

  static bool _qualifies(NudgeScope scope, {required bool starred}) =>
      switch (scope) {
        NudgeScope.off => false,
        NudgeScope.everyone => true,
        NudgeScope.starred => starred,
      };
}

/// A chat's identity for the seen ledger: the thread plus its last message's
/// time, so a new message in the same thread is new. A chat without a thread
/// id cannot be keyed and never nudges.
String? _chatKey(ChatMessage chat) {
  final chatId = chat.chatId;
  if (chatId == null) return null;
  return '$chatId|${chat.sent.millisecondsSinceEpoch ~/ 1000}';
}
