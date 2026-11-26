// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../model/email.dart';
import '../model/meeting.dart';

/// Every meeting the inbox knows about, keyed by id, and four indexes naming
/// the role each plays: today's window, the multi-day agenda, the event an
/// invite email refers to, and the reference pool of calendar events spanning
/// the invites' dates. One meeting can sit in several indexes, so reloading
/// one index keeps the members another still claims.
class MeetingsStore {
  final Map<String, Meeting> _byId = {};
  List<String> _todayIds = [];
  List<String> _agendaIds = [];
  Map<String, String> _inviteMeetingIds = {};
  Set<String> _referenceIds = {};

  /// The first of today's remaining meetings.
  Meeting? get nextMeeting => _todayIds.isEmpty ? null : _byId[_todayIds.first];

  /// Today's meetings after [nextMeeting].
  List<Meeting> get laterToday => _resolve(_todayIds.skip(1));

  /// [nextMeeting] followed by [laterToday].
  List<Meeting> get todayMeetings => _resolve(_todayIds);

  int get todayCount => _todayIds.length;

  /// The agenda window, in start order; empty until [loadAgenda].
  List<Meeting> get agendaMeetings => _resolve(_agendaIds);

  List<Meeting> get allKnownMeetings => List.unmodifiable(_byId.values);

  /// Invite email id to the meeting it refers to.
  Map<String, Meeting> get inviteMeetings => {
    for (final MapEntry(key: emailId, value: id) in _inviteMeetingIds.entries)
      emailId: ?_byId[id],
  };

  List<Meeting> get conflictReferenceMeetings => _resolve(_referenceIds);

  Meeting? meetingWithId(String id) => _byId[id];

  /// The meeting [email] invites to: one of today's that it matches, else
  /// the event its invite was resolved to.
  Meeting? meetingMatching(Email email) {
    for (final meeting in todayMeetings) {
      if (meeting.matches(email)) return meeting;
    }
    final id = _inviteMeetingIds[email.id];
    return id == null ? null : _byId[id];
  }

  void loadToday({Meeting? next, required List<Meeting> laterToday}) {
    _drop(_todayIds, _retained(excluding: _Index.today));
    final meetings = [?next, ...laterToday];
    for (final meeting in meetings) {
      _byId[meeting.id] = meeting;
    }
    _todayIds = [for (final meeting in meetings) meeting.id];
  }

  void loadAgenda(List<Meeting> meetings) {
    _drop(_agendaIds, _retained(excluding: _Index.agenda));
    for (final meeting in meetings) {
      _byId[meeting.id] = meeting;
    }
    _agendaIds = [for (final meeting in meetings) meeting.id];
  }

  /// Replaces both invite indexes: [matched] maps invite email ids to their
  /// events, [reference] is the calendar pool.
  void loadInvites({
    required Map<String, Meeting> matched,
    required List<Meeting> reference,
  }) {
    final retained = {..._todayIds, ..._agendaIds};
    _drop(_inviteMeetingIds.values, retained);
    _drop(_referenceIds, retained);
    _inviteMeetingIds = {};
    _referenceIds = {};
    for (final MapEntry(key: emailId, value: meeting) in matched.entries) {
      _byId[meeting.id] = meeting;
      _inviteMeetingIds[emailId] = meeting.id;
    }
    for (final meeting in reference) {
      _byId[meeting.id] = meeting;
      _referenceIds.add(meeting.id);
    }
  }

  void put(Meeting meeting) => _byId[meeting.id] = meeting;

  /// Removes [id] from the store and every index, returning a function that
  /// puts everything back as it was.
  void Function() remove(String id) {
    final byId = Map.of(_byId);
    final todayIds = _todayIds;
    final agendaIds = _agendaIds;
    final inviteMeetingIds = _inviteMeetingIds;
    final referenceIds = _referenceIds;

    _todayIds = [..._todayIds]..remove(id);
    _agendaIds = [..._agendaIds]..remove(id);
    _referenceIds = {..._referenceIds}..remove(id);
    _inviteMeetingIds = Map.of(_inviteMeetingIds)
      ..removeWhere((_, meetingId) => meetingId == id);
    _byId.remove(id);

    return () {
      _byId
        ..clear()
        ..addAll(byId);
      _todayIds = todayIds;
      _agendaIds = agendaIds;
      _inviteMeetingIds = inviteMeetingIds;
      _referenceIds = referenceIds;
    };
  }

  /// Sets `hasConflict` on every meeting that overlaps another. Declined
  /// meetings count on neither side: the user is not going.
  void recomputeConflicts() {
    final pool = _byId.values.toList();
    for (final meeting in pool) {
      _byId[meeting.id] = meeting.copyWith(
        hasConflict: _overlapsAny(meeting, pool),
      );
    }
  }

  void clear() {
    _byId.clear();
    _todayIds = [];
    _agendaIds = [];
    _inviteMeetingIds = {};
    _referenceIds = {};
  }

  static bool _overlapsAny(Meeting meeting, List<Meeting> pool) {
    if (meeting.responseStatus == MeetingResponse.declined) return false;
    return pool.any(
      (other) =>
          other.id != meeting.id &&
          other.responseStatus != MeetingResponse.declined &&
          other.start.isBefore(meeting.end) &&
          meeting.start.isBefore(other.end),
    );
  }

  List<Meeting> _resolve(Iterable<String> ids) => [
    for (final id in ids) ?_byId[id],
  ];

  Set<String> _retained({required _Index excluding}) => {
    if (excluding != _Index.today) ..._todayIds,
    if (excluding != _Index.agenda) ..._agendaIds,
    if (excluding != _Index.invites) ..._inviteMeetingIds.values,
    if (excluding != _Index.reference) ..._referenceIds,
  };

  void _drop(Iterable<String> ids, Set<String> retained) {
    for (final id in ids.toList()) {
      if (!retained.contains(id)) _byId.remove(id);
    }
  }
}

enum _Index { today, agenda, invites, reference }
