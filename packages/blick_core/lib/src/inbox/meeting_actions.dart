// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _MeetingActions on _InboxCore {
  /// The first of today's remaining meetings.
  Meeting? get nextMeeting => _meetings.nextMeeting;

  /// Today's meetings after [nextMeeting].
  List<Meeting> get laterToday => _meetings.laterToday;

  /// Every attendable meeting in the agenda window, in start order; empty
  /// until [refreshAgenda] has run.
  List<Meeting> get agendaMeetings => _meetings.agendaMeetings;

  /// Every meeting known: today's, the agenda's, invite referents and the
  /// conflict reference pool.
  List<Meeting> get allKnownMeetings => _meetings.allKnownMeetings;

  /// Invite email id to the meeting it refers to.
  Map<String, Meeting> get inviteMeetings => _meetings.inviteMeetings;

  /// Calendar events spanning the invites' dates, checked for conflicts with
  /// invites outside today.
  List<Meeting> get conflictReferenceMeetings =>
      _meetings.conflictReferenceMeetings;

  Meeting? meetingWithId(String id) => _meetings.meetingWithId(id);

  /// The meeting in progress or next up at [referenceDate]: the first of
  /// today's that has not ended, so the card moves on at the minute a
  /// meeting ends without waiting for a refresh.
  Meeting? currentMeeting(DateTime referenceDate) {
    for (final meeting in _meetings.todayMeetings) {
      if (meeting.end.isAfter(referenceDate)) return meeting;
    }
    return null;
  }

  /// Today's meetings after [currentMeeting] at [referenceDate].
  List<Meeting> remainingLaterToday(DateTime referenceDate) => _meetings
      .todayMeetings
      .where((meeting) => meeting.end.isAfter(referenceDate))
      .skip(1)
      .toList();

  /// The meeting [email] invites to, so an RSVP from the mail row takes the
  /// same path as one from the meeting card.
  Meeting? meetingMatching(Email email) => _meetings.meetingMatching(email);

  /// Fetches the agenda window of [days] from the start of today. Throws so
  /// the agenda can show its own failure state.
  Future<void> refreshAgenda({int days = Inbox.agendaDayCount}) async {
    final start = startOfDay(_now());
    final end = wallClockAt(start, start.year, start.month, start.day + days);
    _meetings.loadAgenda(await _graph.eventsInRange(start, end));
    _recomputeConflicts();
    _changed();
  }

  Future<void> scheduleMeeting({
    required String subject,
    required String notes,
    required DateTime start,
    required DateTime end,
    required List<String> attendees,
    required bool teams,
  }) async {
    await _graph.createMeeting(
      subject: subject,
      notes: notes,
      start: start,
      end: end,
      attendees: attendees,
      teams: teams,
    );
    showTransientMessage(
      'Invitation sent for "${truncate(subject, maxLength: 30)}".',
      TransientKind.info,
    );
    await refresh();
  }

  /// Free and busy from [start] to [end] for the user and [attendees], keyed
  /// by lowercased address. A calendar Graph could not read has no slots.
  Future<Map<String, FreeBusy>> freeBusy(
    List<String> attendees, {
    required DateTime start,
    required DateTime end,
  }) async {
    final me = _graph.currentUserMail;
    final addresses = [
      if (me.isNotEmpty) me,
      ...attendees.where((a) => a.toLowerCase() != me.toLowerCase()),
    ];
    if (addresses.isEmpty) return {};
    final found = await _graph.schedules(
      addresses,
      start: start,
      end: end,
      interval: Inbox.freeBusyInterval,
    );
    return {
      for (final info in found)
        info.scheduleId.toLowerCase(): FreeBusy.fromView(
          start: start,
          interval: const Duration(minutes: Inbox.freeBusyInterval),
          availabilityView: info.errorMessage == null
              ? info.availabilityView ?? ''
              : '',
        ),
    };
  }

  /// Optimistic RSVP to [meetingId], or to [nextMeeting] when null. On
  /// success the meeting's invite emails still unread are marked read; the
  /// conflict flags follow the new response either way.
  Future<void> respondToMeeting(
    MeetingResponse response, {
    String? meetingId,
  }) async {
    final id = meetingId ?? nextMeeting?.id;
    final meeting = id == null ? null : _meetings.meetingWithId(id);
    if (meeting == null) return;
    final previous = meeting.responseStatus;
    _meetings.put(meeting.copyWith(responseStatus: response));
    _recomputeConflicts();
    _changed();
    try {
      await _graph.respondToMeeting(meeting.id, response);
    } catch (error, stack) {
      _meetings.put(meeting.copyWith(responseStatus: previous));
      _recomputeConflicts();
      _changed();
      _rethrowSignIn(error, stack);
      return;
    }
    await _markMatchingInviteEmailsRead(meeting);
  }

  /// Optimistically removes the meeting everywhere, so the next one moves up,
  /// and puts it back if Graph refuses the delete.
  Future<void> deleteMeeting(String meetingId) async {
    if (_meetings.meetingWithId(meetingId) == null) return;
    final restore = _meetings.remove(meetingId);
    _recomputeConflicts();
    _changed();
    try {
      await _graph.deleteEvent(meetingId);
    } catch (error, stack) {
      restore();
      _recomputeConflicts();
      _changed();
      _rethrowSignIn(error, stack);
    }
  }

  Future<void> _markMatchingInviteEmailsRead(Meeting meeting) async {
    final ids = [
      for (final email in _summary?.emails ?? const <Email>[])
        if (meeting.matches(email)) email.id,
    ];
    for (final id in ids) {
      await markRead(id);
    }
  }

  Future<({Meeting? next, List<Meeting> laterToday, bool failed})>
  _fetchMeetings() async {
    try {
      final result = await _graph.todaysMeetings();
      return (next: result.next, laterToday: result.laterToday, failed: false);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return (next: null, laterToday: <Meeting>[], failed: true);
    }
  }

  /// The calendar events from [start] to [end], or null when the read fails.
  Future<List<Meeting>?> meetingsBetween(DateTime start, DateTime end) async {
    try {
      return await _graph.eventsInRange(start, end);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return null;
    }
  }

  /// Calendar events across the dates [invites] refer to: the conflict pool
  /// and what invites are resolved against. Empty on failure, since this
  /// only adds detail to the rows.
  Future<List<Meeting>> _fetchConflictReferenceMeetings(
    List<Email> invites,
  ) async {
    final starts = invites.map((e) => e.meetingStart).nonNulls;
    final ends = invites.map((e) => e.meetingEnd).nonNulls;
    if (starts.isEmpty || ends.isEmpty) return [];
    final earliest = starts.reduce((a, b) => a.isBefore(b) ? a : b);
    final latest = ends.reduce((a, b) => a.isAfter(b) ? a : b);
    try {
      return await _graph.eventsInRange(earliest, latest);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return [];
    }
  }

  /// Resolves each invite email to its calendar event: by subject and start
  /// time first, then by the invitation's iCalUId. An invite with no event
  /// is left out; its row shows it as removed.
  Future<Map<String, Meeting>> _matchInvitesToCalendar(
    List<Email> emails,
    List<Meeting> calendar,
  ) async {
    final result = <String, Meeting>{};
    for (final email in emails.where((e) => e.isInvite)) {
      final bySubject = calendar.where((m) => m.matches(email)).firstOrNull;
      if (bySubject != null) {
        result[email.id] = bySubject;
        continue;
      }
      final uid = (await _graph.fetchInviteICalUId(email.id))?.toLowerCase();
      if (uid == null) continue;
      final byUid = calendar
          .where((m) => m.iCalUId?.toLowerCase() == uid)
          .firstOrNull;
      if (byUid != null) result[email.id] = byUid;
    }
    return result;
  }

  @override
  Future<void> _rebuildInviteCaches(List<Email> emails) async {
    final invites = emails.where((e) => e.isInvite).toList();
    final reference = await _fetchConflictReferenceMeetings(invites);
    final matched = await _matchInvitesToCalendar(emails, reference);
    _meetings.loadInvites(matched: matched, reference: reference);
    _recomputeConflicts();
    _changed();
  }

  void _recomputeConflicts() {
    if (_summary != null) _meetings.recomputeConflicts();
  }
}
