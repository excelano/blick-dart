// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'graph_api.dart';

const _eventSelect =
    'id,subject,organizer,start,end,onlineMeeting,responseStatus,'
    'isCancelled,isAllDay,iCalUId';

const _globalObjectIdFilter =
    "singleValueExtendedProperties(\$filter=id eq "
    "'Binary {6ED8DA90-450B-101B-98DA-00AA003F1305} Id 0x3')";

/// One attendee's row of a `getSchedule` answer.
class ScheduleInformation {
  const ScheduleInformation({
    required this.scheduleId,
    this.availabilityView,
    this.errorMessage,
  });

  final String scheduleId;

  /// One digit per slot, as `FreeBusy.fromView` reads it; null when Graph
  /// could not read the calendar.
  final String? availabilityView;
  final String? errorMessage;
}

mixin _CalendarApi on _GraphApiBase {
  /// The remaining attendable meetings of today, from now to the start of
  /// tomorrow: the next one and the rest in start order, without all-day
  /// events. calendarView expands recurring events, which `/me/events` would
  /// not.
  Future<({Meeting? next, List<Meeting> laterToday})> todaysMeetings() async {
    final window = todayMeetingWindow(now: _now());
    final page = await _http.get(
      '/me/calendarView',
      query: {
        'startDateTime': _isoSeconds(window.start),
        'endDateTime': _isoSeconds(window.end),
        r'$top': '10',
        r'$orderby': 'start/dateTime',
        r'$select': _eventSelect,
      },
    );
    final meetings = [
      for (final meeting in _attendableMeetings(page))
        if (!meeting.isAllDay) meeting,
    ];
    if (meetings.isEmpty) return (next: null, laterToday: <Meeting>[]);

    final withConflicts = [
      for (final (index, meeting) in meetings.indexed)
        meeting.copyWith(
          hasConflict: meetings.indexed.any(
            (other) =>
                other.$1 != index &&
                other.$2.start.isBefore(meeting.end) &&
                meeting.start.isBefore(other.$2.end),
          ),
        ),
    ];
    return (next: withConflicts.first, laterToday: withConflicts.sublist(1));
  }

  /// Events overlapping [start] to [end], without conflict marking, capped at
  /// 100.
  Future<List<Meeting>> eventsInRange(DateTime start, DateTime end) async {
    final page = await _http.get(
      '/me/calendarView',
      query: {
        'startDateTime': _isoSeconds(start),
        'endDateTime': _isoSeconds(end),
        r'$top': '100',
        r'$orderby': 'start/dateTime',
        r'$select': _eventSelect,
      },
    );
    return [
      for (final meeting in _attendableMeetings(page))
        if (!meeting.isAllDay ||
            (meeting.start.isBefore(end) && meeting.end.isAfter(start)))
          meeting,
    ];
  }

  /// Removes an event; for one the user organizes, Graph also sends
  /// cancellations to the attendees.
  Future<void> deleteEvent(String id) => _http.delete('/me/events/$id');

  /// The mailbox working hours; null when Graph omits them or they do not
  /// parse.
  Future<WorkingHours?> workingHours() async {
    final data = await _http.get('/me/mailboxSettings/workingHours');
    final days = data['daysOfWeek'] as List?;
    final start = data['startTime'] as String?;
    final end = data['endTime'] as String?;
    if (days == null || start == null || end == null) return null;
    return WorkingHours.fromGraph(
      graphDays: days.cast<String>(),
      startTime: start,
      endTime: end,
      windowsTimeZone: (data['timeZone'] as Map?)?['name'] as String?,
    );
  }

  /// Creates an event and returns its id.
  Future<String> createMeeting({
    required String subject,
    required String notes,
    required DateTime start,
    required DateTime end,
    required List<String> attendees,
    required bool teams,
  }) async {
    final created = await _http.post('/me/events', {
      'subject': subject,
      'body': {'contentType': 'Text', 'content': notes},
      'start': _outgoingDateTime(start),
      'end': _outgoingDateTime(end),
      'attendees': [
        for (final address in attendees)
          {
            'emailAddress': {'address': address},
            'type': 'required',
          },
      ],
      'isOnlineMeeting': teams,
      if (teams) 'onlineMeetingProvider': 'teamsForBusiness',
    });
    return created!['id'] as String;
  }

  /// Free and busy for [addresses] between [start] and [end], one slot per
  /// [interval] minutes.
  Future<List<ScheduleInformation>> schedules(
    List<String> addresses, {
    required DateTime start,
    required DateTime end,
    required int interval,
  }) async {
    final page = await _http.post('/me/calendar/getSchedule', {
      'schedules': addresses,
      'startTime': _outgoingDateTime(start),
      'endTime': _outgoingDateTime(end),
      'availabilityViewInterval': interval,
    });
    return [
      for (final item in _items(page ?? const {}))
        ScheduleInformation(
          scheduleId: item['scheduleId'] as String? ?? '',
          availabilityView: item['availabilityView'] as String?,
          errorMessage: (item['error'] as Map?)?['message'] as String?,
        ),
    ];
  }

  /// Accepts, tentatively accepts or declines an event, telling the
  /// organizer. The other responses do nothing.
  Future<void> respondToMeeting(String id, MeetingResponse response) async {
    final action = switch (response) {
      MeetingResponse.accepted => 'accept',
      MeetingResponse.tentativelyAccepted => 'tentativelyAccept',
      MeetingResponse.declined => 'decline',
      _ => null,
    };
    if (action == null) return;
    await _http.post('/me/events/$id/$action', {'sendResponse': true});
  }

  /// The `iCalUId` of the meeting an invitation message refers to: the
  /// message's `PidLidGlobalObjectId`, base64 on the wire, as the uppercase
  /// hex Graph uses for `event.iCalUId`. Null on any failure or when Graph
  /// omits the property.
  Future<String?> fetchInviteICalUId(String messageId) async {
    try {
      final message = await _http.get(
        '/me/messages/$messageId',
        query: {r'$expand': _globalObjectIdFilter},
      );
      final properties = message['singleValueExtendedProperties'] as List?;
      final value = (properties?.firstOrNull as Map?)?['value'] as String?;
      if (value == null) return null;
      return [
        for (final byte in base64Decode(value))
          byte.toRadixString(16).toUpperCase().padLeft(2, '0'),
      ].join();
    } on Exception {
      return null;
    }
  }

  List<Meeting> _attendableMeetings(Map<String, dynamic> page) {
    final meetings = <Meeting>[];
    for (final event in _items(page)) {
      final response = (event['responseStatus'] as Map?)?['response'];
      if (!isAttendableMeeting(
        isCancelled: event['isCancelled'] as bool?,
        response: response as String?,
      )) {
        continue;
      }
      final isAllDay = event['isAllDay'] as bool? ?? false;
      final time = isAllDay ? _allDayDate : _graphTime;
      final start = time(event['start']);
      final end = time(event['end']);
      if (start == null || end == null) continue;
      final organizer = (event['organizer'] as Map?)?['emailAddress'] as Map?;
      meetings.add(
        Meeting(
          id: event['id'] as String,
          subject: event['subject'] as String? ?? '',
          organizer: organizer?['name'] as String? ?? '',
          organizerEmail: organizer?['address'] as String?,
          start: start,
          end: end,
          joinUrl: (event['onlineMeeting'] as Map?)?['joinUrl'] as String?,
          responseStatus: MeetingResponse.fromGraph(response),
          hasConflict: false,
          isAllDay: isAllDay,
          iCalUId: event['iCalUId'] as String?,
        ),
      );
    }
    return meetings;
  }

  /// Graph gives an all-day event's dates as midnight UTC whatever the
  /// mailbox's zone, so the date is kept and not converted.
  DateTime? _allDayDate(Object? value) {
    final date = _graphTime(value)?.toUtc();
    return date == null
        ? null
        : wallClockAt(_now(), date.year, date.month, date.day);
  }

  Map<String, String> _outgoingDateTime(DateTime instant) => {
    'dateTime': _isoSeconds(instant).replaceFirst('Z', ''),
    'timeZone': 'UTC',
  };
}
