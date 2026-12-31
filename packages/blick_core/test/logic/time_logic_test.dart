// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

late tz.Location chicago;

tz.TZDateTime inChicago(
  int month,
  int day,
  int hour, [
  int minute = 0,
  int year = 2026,
]) => tz.TZDateTime(chicago, year, month, day, hour, minute);

Matcher sameMoment(DateTime expected) => predicate<DateTime?>(
  (actual) => actual != null && actual.isAtSameMomentAs(expected),
  'the same moment as $expected',
);

void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
    chicago = tz.getLocation('America/Chicago');
  });

  group('WorkingHours', () {
    WorkingHours weekdays() => WorkingHours.fromGraph(
      graphDays: ['monday', 'tuesday', 'wednesday', 'thursday', 'friday'],
      startTime: '08:00:00.0000000',
      endTime: '17:00:00.0000000',
      windowsTimeZone: 'Central Standard Time',
    )!;

    tz.TZDateTime at(int day, int hour, [int minute = 0, tz.Location? zone]) =>
        tz.TZDateTime(zone ?? chicago, 2026, 11, day, hour, minute);

    test('parses the Graph shape and maps the Windows zone', () {
      final hours = weekdays();
      expect(hours.weekdays, {2, 3, 4, 5, 6});
      expect(hours.startMinute, 480);
      expect(hours.endMinute, 1020);
      expect(hours.timeZone.name, 'America/Chicago');
    });

    test('inside and outside the window', () {
      final hours = weekdays();
      expect(hours.contains(at(23, 8)), isTrue);
      expect(hours.contains(at(23, 16, 59)), isTrue);
      expect(hours.contains(at(23, 17)), isFalse);
      expect(hours.contains(at(23, 7, 59)), isFalse);
      expect(hours.contains(at(21, 10)), isFalse);
    });

    test('judges in the mailbox zone, not the device', () {
      final tokyo = tz.getLocation('Asia/Tokyo');
      expect(weekdays().contains(at(24, 0, 0, tokyo)), isTrue);
    });

    test('an overnight shift spans midnight', () {
      final night = WorkingHours.fromGraph(
        graphDays: ['monday'],
        startTime: '22:00:00',
        endTime: '06:00:00',
        windowsTimeZone: 'Central Standard Time',
      )!;
      expect(night.contains(at(23, 23)), isTrue);
      expect(night.contains(at(24, 5)), isTrue);
      expect(night.contains(at(24, 23)), isFalse);
    });

    test('an unknown zone falls back', () {
      final hours = WorkingHours.fromGraph(
        graphDays: ['monday'],
        startTime: '08:00:00',
        endTime: '17:00:00',
        windowsTimeZone: 'Nowhere Standard Time',
        fallback: chicago,
      )!;
      expect(hours.timeZone, chicago);
    });

    test('an IANA name is accepted directly', () {
      expect(WindowsTimeZone.location('Europe/Berlin')?.name, 'Europe/Berlin');
    });

    test('every table zone exists in the database', () {
      for (final windows in [
        'India Standard Time',
        'Nepal Standard Time',
        'Argentina Standard Time',
        'Myanmar Standard Time',
        'Greenland Standard Time',
        'Greenwich Standard Time',
        'FLE Standard Time',
        'US Eastern Standard Time',
        'UTC-11',
      ]) {
        expect(WindowsTimeZone.location(windows), isNotNull, reason: windows);
      }
    });

    test('rejects empty or malformed input', () {
      expect(
        WorkingHours.fromGraph(
          graphDays: [],
          startTime: '08:00:00',
          endTime: '17:00:00',
        ),
        isNull,
      );
      expect(
        WorkingHours.fromGraph(
          graphDays: ['monday'],
          startTime: 'x',
          endTime: '17:00:00',
        ),
        isNull,
      );
    });

    test('summarises the days and times', () {
      expect(weekdays().summary(), 'Mon, Tue, Wed, Thu, Fri, 8:00–17:00');
      final weekend = WorkingHours.fromGraph(
        graphDays: ['saturday', 'sunday'],
        startTime: '09:30:00',
        endTime: '12:00:00',
      )!;
      expect(weekend.summary(), 'Sun, Sat, 9:30–12:00');
      expect(weekend.summary(firstWeekday: 2), 'Sat, Sun, 9:30–12:00');
    });
  });

  group('DailyBrief', () {
    String label(DateTime _) => 'T';

    test('a labelled first meeting names its account', () {
      final brief = DailyBrief.compose(
        meetings: [
          DailyBriefMeeting(
            subject: 'Standup',
            start: inChicago(11, 23, 9),
            label: 'contoso',
          ),
        ],
        unreadEmails: 0,
        unreadChats: 0,
        timeStyle: label,
      );
      expect(brief.title, 'First up: Standup (contoso) at T');
    });

    test('leads with the earliest meeting', () {
      final brief = DailyBrief.compose(
        meetings: [
          DailyBriefMeeting(subject: 'Later', start: inChicago(11, 23, 14)),
          DailyBriefMeeting(subject: 'Standup', start: inChicago(11, 23, 9)),
        ],
        unreadEmails: 4,
        unreadChats: 1,
        timeStyle: label,
      );
      expect(brief.title, 'First up: Standup at T');
      expect(brief.body, '2 meetings today, 4 unread emails, 1 unread chat.');
    });

    test('a single meeting skips the count', () {
      final brief = DailyBrief.compose(
        meetings: [
          DailyBriefMeeting(subject: 'Review', start: inChicago(11, 23, 9)),
        ],
        unreadEmails: 1,
        unreadChats: 0,
        timeStyle: label,
      );
      expect(brief.body, '1 unread email, no unread chats.');
    });

    test('an empty day', () {
      final brief = DailyBrief.compose(
        meetings: [],
        unreadEmails: 0,
        unreadChats: 0,
        timeStyle: label,
      );
      expect(brief.title, 'No meetings today');
      expect(brief.body, 'no unread emails, no unread chats.');
    });

    test('fires later today when the time is ahead', () {
      expect(
        DailyBrief.nextFireDate(
          now: inChicago(11, 23, 6),
          minuteOfDay: 450,
          weekdaysOnly: true,
        ),
        sameMoment(inChicago(11, 23, 7, 30)),
      );
    });

    test('rolls to tomorrow once the time has passed', () {
      expect(
        DailyBrief.nextFireDate(
          now: inChicago(11, 23, 8),
          minuteOfDay: 450,
          weekdaysOnly: true,
        ),
        sameMoment(inChicago(11, 24, 7, 30)),
      );
    });

    test('weekdays only skips the weekend', () {
      expect(
        DailyBrief.nextFireDate(
          now: inChicago(11, 20, 9),
          minuteOfDay: 450,
          weekdaysOnly: true,
        ),
        sameMoment(inChicago(11, 23, 7, 30)),
      );
      expect(
        DailyBrief.nextFireDate(
          now: inChicago(11, 20, 9),
          minuteOfDay: 450,
          weekdaysOnly: false,
        ),
        sameMoment(inChicago(11, 21, 7, 30)),
      );
    });
  });

  group('ReminderPreset', () {
    test('one hour is always offered', () {
      final now = inChicago(11, 20, 23, 30);
      expect(
        ReminderPreset.inOneHour.date(from: now),
        sameMoment(now.add(const Duration(hours: 1))),
      );
    });

    test('evening is offered early in the day', () {
      expect(
        ReminderPreset.thisEvening.date(from: inChicago(11, 20, 9)),
        sameMoment(inChicago(11, 20, 18)),
      );
    });

    test('evening is dropped when too close', () {
      expect(
        ReminderPreset.thisEvening.date(from: inChicago(11, 20, 16, 30)),
        isNull,
      );
      expect(
        ReminderPreset.thisEvening.date(from: inChicago(11, 20, 19)),
        isNull,
      );
    });

    test('tomorrow morning is the next day at eight', () {
      expect(
        ReminderPreset.tomorrowMorning.date(from: inChicago(11, 20, 23, 50)),
        sameMoment(inChicago(11, 21, 8)),
      );
    });

    test('tomorrow morning crosses the end of daylight saving', () {
      expect(
        ReminderPreset.tomorrowMorning.date(from: inChicago(10, 31, 22)),
        sameMoment(inChicago(11, 1, 8)),
      );
    });

    test('next week is the coming Monday', () {
      expect(
        ReminderPreset.nextWeek.date(from: inChicago(11, 20, 10)),
        sameMoment(inChicago(11, 23, 8)),
      );
    });

    test('next week from Monday skips a week', () {
      expect(
        ReminderPreset.nextWeek.date(from: inChicago(11, 23, 7)),
        sameMoment(inChicago(11, 30, 8)),
      );
    });

    test('next week from Sunday is not tomorrow', () {
      expect(
        ReminderPreset.nextWeek.date(from: inChicago(11, 22, 10)),
        sameMoment(inChicago(11, 30, 8)),
      );
    });

    test('available skips presets that do not apply', () {
      final presets = ReminderPreset.available(
        at: inChicago(11, 20, 17),
      ).map((entry) => entry.preset);
      expect(presets, [
        ReminderPreset.inOneHour,
        ReminderPreset.tomorrowMorning,
        ReminderPreset.nextWeek,
      ]);
    });
  });

  group('FreeBusy', () {
    final start = DateTime.fromMillisecondsSinceEpoch(
      1800000000 * 1000,
      isUtc: true,
    );
    const half = Duration(minutes: 30);

    DateTime at(double slots) =>
        start.add(Duration(seconds: (slots * 1800).round()));

    FreeBusy view(String availabilityView) => FreeBusy.fromView(
      start: start,
      interval: half,
      availabilityView: availabilityView,
    );

    test('parses each Graph code', () {
      expect(view('01234x').slots, [
        Availability.free,
        Availability.tentative,
        Availability.busy,
        Availability.away,
        Availability.workingElsewhere,
        Availability.unknown,
      ]);
    });

    test('availability outside the view is unknown', () {
      final fb = view('00');
      expect(fb.availabilityAt(at(-1)), Availability.unknown);
      expect(fb.availabilityAt(at(2)), Availability.unknown);
      expect(fb.availabilityAt(at(1.5)), Availability.free);
    });

    test('a range reports the worst slot', () {
      final fb = view('0120');
      expect(fb.availabilityBetween(at(0), at(1)), Availability.free);
      expect(fb.availabilityBetween(at(0), at(2)), Availability.tentative);
      expect(fb.availabilityBetween(at(0), at(4)), Availability.busy);
    });

    test('finds the first slot everyone has free', () {
      final found = FreeBusy.firstCommonOpening(
        [view('00220000'), view('20000200')],
        duration: half * 2,
        notBefore: at(0),
        notAfter: at(8),
      );
      expect(found, sameMoment(at(6)));
    });

    test('working elsewhere does not block', () {
      final found = FreeBusy.firstCommonOpening(
        [view('44')],
        duration: half * 2,
        notBefore: at(0),
        notAfter: at(2),
      );
      expect(found, sameMoment(at(0)));
    });

    test('rounds the start up to the next slot', () {
      final found = FreeBusy.firstCommonOpening(
        [view('0000')],
        duration: half,
        notBefore: at(1.2),
        notAfter: at(4),
      );
      expect(found, sameMoment(at(2)));
    });

    test('no opening when the window is full', () {
      expect(
        FreeBusy.firstCommonOpening(
          [view('0202')],
          duration: half * 2,
          notBefore: at(0),
          notAfter: at(4),
        ),
        isNull,
      );
    });

    test('unknown slots block', () {
      expect(
        FreeBusy.firstCommonOpening(
          [view('00')],
          duration: half * 3,
          notBefore: at(0),
          notAfter: at(3),
        ),
        isNull,
      );
    });
  });

  group('time text', () {
    final now = DateTime.fromMillisecondsSinceEpoch(
      1800000000 * 1000,
      isUtc: true,
    );

    test('untilTime phrases the gap', () {
      String until(Duration gap) => untilTime(now.add(gap), referenceDate: now);
      expect(until(const Duration(seconds: -1)), 'now');
      expect(until(const Duration(minutes: 3)), 'soon');
      expect(until(const Duration(minutes: 4)), 'in 4 min');
      expect(until(const Duration(minutes: 60)), 'in 1 hour');
      expect(until(const Duration(minutes: 120)), 'in 2 hours');
      expect(until(const Duration(minutes: 75)), 'in 1h 15m');
    });

    test('meeting liveness', () {
      bool imminent(int seconds) => isMeetingImminent(
        now.add(Duration(seconds: seconds)),
        referenceDate: now,
      );
      expect(imminent(180), isTrue);
      expect(imminent(181), isFalse);
      expect(imminent(-1), isFalse);
      expect(
        meetingInProgress(
          now.subtract(const Duration(minutes: 5)),
          referenceDate: now,
        ),
        isTrue,
      );
      expect(
        meetingIsLive(now.add(const Duration(minutes: 2)), referenceDate: now),
        isTrue,
      );
      expect(
        meetingIsLive(now.add(const Duration(minutes: 20)), referenceDate: now),
        isFalse,
      );
    });

    test('meetingTimeRange compacts the range', () {
      expect(
        meetingTimeRange(inChicago(11, 2, 21), inChicago(11, 2, 21, 30)),
        '9-9:30 PM',
      );
      expect(
        meetingTimeRange(inChicago(11, 2, 21), inChicago(11, 2, 22)),
        '9-10 PM',
      );
      expect(
        meetingTimeRange(inChicago(11, 2, 11, 30), inChicago(11, 2, 12, 30)),
        '11:30 AM-12:30 PM',
      );
      expect(
        meetingTimeRange(inChicago(11, 2, 0), inChicago(11, 2, 0, 45)),
        '12-12:45 AM',
      );
      expect(
        meetingTimeRange(
          inChicago(11, 2, 21),
          inChicago(11, 2, 21, 30),
          includePeriod: false,
        ),
        '9-9:30',
      );
    });

    test('relativeTime counts back', () {
      String ago(Duration gap) =>
          relativeTime(now.subtract(gap), now: now, clock: null);
      expect(ago(const Duration(seconds: 59)), 'just now');
      expect(ago(const Duration(minutes: 1)), '1 min ago');
      expect(ago(const Duration(minutes: 59)), '59 min ago');
      expect(ago(const Duration(hours: 1)), '1 hour ago');
      expect(ago(const Duration(hours: 5)), '5 hours ago');
      expect(ago(const Duration(hours: 24)), 'yesterday');
      expect(ago(const Duration(days: 3)), '3 days ago');
    });

    test('formatTimeOfDay in 12 and 24 hour forms', () {
      expect(formatTimeOfDay(inChicago(11, 2, 14)), '2:00 PM');
      expect(formatTimeOfDay(inChicago(11, 2, 0, 5)), '12:05 AM');
      expect(formatTimeOfDay(inChicago(11, 2, 14), use24Hour: true), '14:00');
    });

    test('formatMeetingTime names today and tomorrow', () {
      final today = inChicago(11, 26, 8);
      expect(
        formatMeetingTime(inChicago(11, 26, 15), now: today),
        'Today at 3:00 PM',
      );
      expect(
        formatMeetingTime(inChicago(11, 27, 9, 30), now: today),
        'Tomorrow at 9:30 AM',
      );
      expect(
        formatMeetingTime(inChicago(12, 5, 14), now: today),
        'Dec 5 at 2:00 PM',
      );
      expect(
        formatMeetingTimeRange(
          inChicago(11, 26, 15),
          inChicago(11, 26, 16),
          now: today,
        ),
        'Today at 3:00 PM – 4:00 PM',
      );
    });

    test('formatMeetingTimeRange names the days of an all-day event', () {
      String range(int from, int to) => formatMeetingTimeRange(
        inChicago(11, from, 0),
        inChicago(11, to, 0),
        now: inChicago(11, 26, 8),
        isAllDay: true,
      );
      expect(range(26, 27), 'Today, all day');
      expect(range(27, 28), 'Tomorrow, all day');
      expect(range(28, 29), 'Nov 28, all day');
      expect(range(26, 29), 'Today – Nov 28, all day');
    });

    test('truncate flattens lines and cuts with an ellipsis', () {
      expect(truncate('a\nb\r', maxLength: 10), 'a b');
      expect(truncate('abcdefgh', maxLength: 5), 'abcd…');
      expect(truncate('abcde', maxLength: 5), 'abcde');
    });
  });
}
