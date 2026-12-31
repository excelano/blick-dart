// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'support.dart';

void main() {
  tzdata.initializeTimeZones();
  final now = tz.TZDateTime(tz.UTC, 2026, 11, 26, 14);
  final log = <http.Request>[];
  setUp(log.clear);

  group('todaysMeetings', () {
    test('asks calendarView for now to the start of tomorrow', () async {
      final api = apiFor(
        (_) async => fixtureResponse('calendar_view.json'),
        log: log,
        now: now,
      );
      await api.todaysMeetings();
      expect(log.single.method, 'GET');
      expect(log.single.url.path, '/v1.0/me/calendarView');
      expect(log.single.url.queryParameters, {
        'startDateTime': '2026-11-26T14:00:00Z',
        'endDateTime': '2026-11-27T00:00:00Z',
        r'$top': '10',
        r'$orderby': 'start/dateTime',
        r'$select':
            'id,subject,organizer,start,end,onlineMeeting,responseStatus,'
            'isCancelled,isAllDay,iCalUId',
      });
    });

    test('drops cancelled, declined and undatable events', () async {
      final api = apiFor(
        (_) async => fixtureResponse('calendar_view.json'),
        now: now,
      );
      final result = await api.todaysMeetings();
      expect(
        [result.next!.id, ...result.laterToday.map((m) => m.id)],
        ['ev1', 'ev2', 'ev3'],
      );
    });

    test('maps the event fields', () async {
      final api = apiFor(
        (_) async => fixtureResponse('calendar_view.json'),
        now: now,
      );
      final next = (await api.todaysMeetings()).next!;
      expect(next.subject, 'Standup');
      expect(next.organizer, 'Ada');
      expect(next.organizerEmail, 'ada@contoso.com');
      expect(next.start, DateTime.utc(2026, 11, 26, 15));
      expect(next.end, DateTime.utc(2026, 11, 26, 16));
      expect(next.joinUrl, 'https://teams.microsoft.com/l/meetup-join/abc');
      expect(next.responseStatus, MeetingResponse.accepted);
      expect(next.iCalUId, '040000008200E00074C5B7101A82E008');
    });

    test('marks overlaps but not back-to-back meetings', () async {
      final api = apiFor(
        (_) async => fixtureResponse('calendar_view.json'),
        now: now,
      );
      final result = await api.todaysMeetings();
      expect(result.next!.hasConflict, isTrue);
      expect(result.laterToday[0].hasConflict, isTrue);
      expect(result.laterToday[1].hasConflict, isFalse);
      expect(result.laterToday[1].responseStatus, MeetingResponse.organizer);
      expect(result.laterToday[1].joinUrl, isNull);
    });

    test('an empty day has no next meeting', () async {
      final api = apiFor((_) async => jsonResponse({'value': []}), now: now);
      final result = await api.todaysMeetings();
      expect(result.next, isNull);
      expect(result.laterToday, isEmpty);
    });
  });

  group('all-day events', () {
    Map<String, Object?> event(
      String id,
      String start,
      String end, {
      bool isAllDay = false,
    }) => {
      'id': id,
      'subject': id,
      'start': {'dateTime': start, 'timeZone': 'UTC'},
      'end': {'dateTime': end, 'timeZone': 'UTC'},
      'responseStatus': {'response': 'accepted'},
      'isAllDay': isAllDay,
    };
    final page = {
      'value': [
        event(
          'holiday',
          '2026-11-26T00:00:00.0000000',
          '2026-11-27T00:00:00.0000000',
          isAllDay: true,
        ),
        event(
          'standup',
          '2026-11-26T15:00:00.0000000',
          '2026-11-26T16:00:00.0000000',
        ),
      ],
    };

    test('are not the next meeting and conflict with nothing', () async {
      final api = apiFor((_) async => jsonResponse(page), now: now);
      final result = await api.todaysMeetings();
      expect(result.next!.id, 'standup');
      expect(result.next!.hasConflict, isFalse);
      expect(result.laterToday, isEmpty);
    });

    for (final zone in ['America/Chicago', 'Asia/Tokyo']) {
      test('keep their date in $zone', () async {
        final location = tz.getLocation(zone);
        final api = apiFor(
          (_) async => jsonResponse(page),
          now: tz.TZDateTime(location, 2026, 11, 26, 9),
        );
        final events = await api.eventsInRange(
          tz.TZDateTime(location, 2026, 11, 26),
          tz.TZDateTime(location, 2026, 11, 27),
        );
        expect(events.first.isAllDay, isTrue);
        expect(events.first.start, tz.TZDateTime(location, 2026, 11, 26));
        expect(events.first.end, tz.TZDateTime(location, 2026, 11, 27));
        expect(events.last.isAllDay, isFalse);
      });

      test('outside the days asked for are left out in $zone', () async {
        final location = tz.getLocation(zone);
        final api = apiFor(
          (_) async => jsonResponse(page),
          now: tz.TZDateTime(location, 2026, 11, 25, 9),
        );
        for (final day in [25, 27]) {
          final events = await api.eventsInRange(
            tz.TZDateTime(location, 2026, 11, day),
            tz.TZDateTime(location, 2026, 11, day + 1),
          );
          expect(events.map((m) => m.id), ['standup']);
        }
      });
    }
  });

  test('eventsInRange asks for 100 events without marking conflicts', () async {
    final api = apiFor(
      (_) async => fixtureResponse('calendar_view.json'),
      log: log,
    );
    final meetings = await api.eventsInRange(
      DateTime.utc(2026, 11, 26),
      DateTime.utc(2026, 11, 30, 12, 30, 15, 400),
    );
    expect(
      log.single.url.queryParameters['startDateTime'],
      '2026-11-26T00:00:00Z',
    );
    expect(
      log.single.url.queryParameters['endDateTime'],
      '2026-11-30T12:30:15Z',
    );
    expect(log.single.url.queryParameters[r'$top'], '100');
    expect(meetings.map((m) => m.id), ['ev1', 'ev2', 'ev3']);
    expect(meetings.any((m) => m.hasConflict), isFalse);
  });

  test('deleteEvent sends DELETE /me/events/{id}', () async {
    final api = apiFor((_) async => http.Response('', 204), log: log);
    await api.deleteEvent('ev1');
    expect(log.single.method, 'DELETE');
    expect(log.single.url.path, '/v1.0/me/events/ev1');
  });

  group('workingHours', () {
    test('reads the mailbox setting', () async {
      final api = apiFor(
        (_) async => jsonResponse({
          'daysOfWeek': ['monday', 'tuesday'],
          'startTime': '08:00:00.0000000',
          'endTime': '17:00:00.0000000',
          'timeZone': {'name': 'UTC'},
        }),
        log: log,
      );
      final hours = await api.workingHours();
      expect(log.single.url.path, '/v1.0/me/mailboxSettings/workingHours');
      expect(hours!.weekdays, {2, 3});
      expect(hours.startMinute, 480);
      expect(hours.endMinute, 1020);
    });

    test('is null when Graph omits the times', () async {
      final api = apiFor(
        (_) async => jsonResponse({
          'daysOfWeek': ['monday'],
        }),
      );
      expect(await api.workingHours(), isNull);
    });
  });

  test('createMeeting posts the event and returns its id', () async {
    final api = apiFor(
      (_) async => jsonResponse({'id': 'new1'}, 201),
      log: log,
    );
    final id = await api.createMeeting(
      subject: 'Sync',
      notes: 'Agenda',
      start: DateTime.utc(2026, 11, 27, 15),
      end: DateTime.utc(2026, 11, 27, 15, 30),
      attendees: ['a@b.c'],
      teams: true,
    );
    expect(id, 'new1');
    expect(log.single.method, 'POST');
    expect(log.single.url.path, '/v1.0/me/events');
    expect(bodyOf(log.single), {
      'subject': 'Sync',
      'body': {'contentType': 'Text', 'content': 'Agenda'},
      'start': {'dateTime': '2026-11-27T15:00:00', 'timeZone': 'UTC'},
      'end': {'dateTime': '2026-11-27T15:30:00', 'timeZone': 'UTC'},
      'attendees': [
        {
          'emailAddress': {'address': 'a@b.c'},
          'type': 'required',
        },
      ],
      'isOnlineMeeting': true,
      'onlineMeetingProvider': 'teamsForBusiness',
    });
  });

  test('createMeeting without Teams omits the provider', () async {
    final api = apiFor((_) async => jsonResponse({'id': 'n'}, 201), log: log);
    await api.createMeeting(
      subject: 's',
      notes: '',
      start: DateTime.utc(2026),
      end: DateTime.utc(2026),
      attendees: [],
      teams: false,
    );
    final body = bodyOf(log.single);
    expect(body['isOnlineMeeting'], false);
    expect(body.containsKey('onlineMeetingProvider'), isFalse);
  });

  test('schedules posts getSchedule and reads each row', () async {
    final api = apiFor(
      (_) async => jsonResponse({
        'value': [
          {'scheduleId': 'a@b.c', 'availabilityView': '0120'},
          {
            'scheduleId': 'x@y.z',
            'error': {
              'message': 'No mailbox',
              'responseCode': 'ErrorMailRecipientNotFound',
            },
          },
        ],
      }),
      log: log,
    );
    final rows = await api.schedules(
      ['a@b.c', 'x@y.z'],
      start: DateTime.utc(2026, 11, 27, 9),
      end: DateTime.utc(2026, 11, 27, 17),
      interval: 30,
    );
    expect(log.single.url.path, '/v1.0/me/calendar/getSchedule');
    expect(bodyOf(log.single), {
      'schedules': ['a@b.c', 'x@y.z'],
      'startTime': {'dateTime': '2026-11-27T09:00:00', 'timeZone': 'UTC'},
      'endTime': {'dateTime': '2026-11-27T17:00:00', 'timeZone': 'UTC'},
      'availabilityViewInterval': 30,
    });
    expect(rows[0].availabilityView, '0120');
    expect(rows[1].availabilityView, isNull);
    expect(rows[1].errorMessage, 'No mailbox');
  });

  group('respondToMeeting', () {
    final cases = {
      MeetingResponse.accepted: 'accept',
      MeetingResponse.tentativelyAccepted: 'tentativelyAccept',
      MeetingResponse.declined: 'decline',
    };
    for (final MapEntry(key: response, value: action) in cases.entries) {
      test('${response.name} posts $action with sendResponse', () async {
        final api = apiFor((_) async => http.Response('', 202), log: log);
        await api.respondToMeeting('ev1', response);
        expect(log.single.url.path, '/v1.0/me/events/ev1/$action');
        expect(bodyOf(log.single), {'sendResponse': true});
      });
    }

    test('the other responses send nothing', () async {
      final api = apiFor((_) async => http.Response('', 202), log: log);
      await api.respondToMeeting('ev1', MeetingResponse.organizer);
      await api.respondToMeeting('ev1', MeetingResponse.none);
      await api.respondToMeeting('ev1', MeetingResponse.notResponded);
      expect(log, isEmpty);
    });
  });

  group('fetchInviteICalUId', () {
    test('expands the global object id and returns uppercase hex', () async {
      final api = apiFor(
        (_) async => jsonResponse({
          'singleValueExtendedProperties': [
            {'id': 'x', 'value': 'BAAAAIIA4AB0xbcQGoLgCA=='},
          ],
        }),
        log: log,
      );
      expect(
        await api.fetchInviteICalUId('m2'),
        '040000008200E00074C5B7101A82E008',
      );
      expect(log.single.url.path, '/v1.0/me/messages/m2');
      expect(
        log.single.url.queryParameters[r'$expand'],
        r"singleValueExtendedProperties($filter=id eq "
        "'Binary {6ED8DA90-450B-101B-98DA-00AA003F1305} Id 0x3')",
      );
    });

    test('is null when the property is absent or the call fails', () async {
      expect(
        await apiFor((_) async => jsonResponse({})).fetchInviteICalUId('m'),
        isNull,
      );
      expect(
        await apiFor(
          (_) async => http.Response('{}', 404),
        ).fetchInviteICalUId('m'),
        isNull,
      );
    });
  });
}
