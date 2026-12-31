// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/agenda/agenda_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../screen_test_support.dart';

final _now = DateTime(2026, 11, 26, 22);

Meeting _meeting(
  String id,
  DateTime start, {
  MeetingResponse status = MeetingResponse.accepted,
  DateTime? end,
}) => Meeting(
  id: id,
  subject: 'Meeting $id',
  organizer: 'Ada',
  start: start,
  end: end ?? start.add(const Duration(minutes: 30)),
  responseStatus: status,
  hasConflict: false,
);

void main() {
  group('groupAgenda', () {
    test('splits meetings at midnight and keeps start order', () {
      final days = groupAgenda([
        _meeting(
          'late',
          DateTime(2026, 11, 26, 23, 45),
          end: DateTime(2026, 11, 27),
        ),
        _meeting('early', DateTime(2026, 11, 27, 0, 15)),
        _meeting('first', DateTime(2026, 11, 26, 22, 30)),
      ], _now);
      expect(days.map((day) => day.date), [
        DateTime.utc(2026, 11, 26),
        DateTime.utc(2026, 11, 27),
      ]);
      expect(days[0].meetings.map((m) => m.id), ['first', 'late']);
      expect(days[1].meetings.map((m) => m.id), ['early']);
    });

    test('buckets UTC instants by the local day', () {
      final days = groupAgenda([
        _meeting(
          'late',
          DateTime(2026, 11, 26, 23, 45).toUtc(),
          end: DateTime(2026, 11, 27).toUtc(),
        ),
        _meeting('early', DateTime(2026, 11, 27, 0, 15).toUtc()),
        _meeting('day7', DateTime(2026, 12, 3, 0, 15).toUtc()),
        _meeting('day6', DateTime(2026, 12, 2, 23, 45).toUtc()),
      ], _now.toUtc());
      expect(days.map((day) => day.date), [
        DateTime.utc(2026, 11, 26),
        DateTime.utc(2026, 11, 27),
        DateTime.utc(2026, 12, 2),
      ]);
      expect(days[0].meetings.single.id, 'late');
      expect(days[1].meetings.single.id, 'early');
    });

    test('keeps seven days and leaves out empty days', () {
      final days = groupAgenda([
        _meeting('day0', DateTime(2026, 11, 26, 23)),
        _meeting('day6', DateTime(2026, 12, 2, 9)),
        _meeting('day7', DateTime(2026, 12, 3, 9)),
        _meeting('yesterday', DateTime(2026, 11, 25, 9)),
      ], _now);
      expect(days.map((day) => day.meetings.single.id), ['day0', 'day6']);
    });
  });

  test('groupAgenda lists a meeting on every day it covers', () {
    final days = groupAgenda([
      _meeting(
        'conference',
        DateTime(2026, 11, 27, 9),
        end: DateTime(2026, 11, 28, 17),
      ),
      _meeting('vacation', DateTime(2026, 11, 24), end: DateTime(2026, 11, 28)),
      _meeting('move', DateTime(2026, 12, 2), end: DateTime(2026, 12, 5)),
    ], _now);
    expect(
      {
        for (final day in days)
          day.date.day: [for (final m in day.meetings) m.id],
      },
      {
        26: ['vacation'],
        27: ['vacation', 'conference'],
        28: ['conference'],
        2: ['move'],
      },
    );
  });

  group('AgendaView', () {
    Widget view(
      List<Meeting> meetings, {
      Set<String> conflictIds = const {},
      void Function(Meeting, MeetingResponse)? onRespond,
    }) => AgendaView(
      meetings: meetings,
      now: _now,
      conflictIds: conflictIds,
      onRespond: onRespond ?? (_, _) {},
      onResolveConflict: (_) {},
      onMeetingAction: (_, _) {},
      onOpenMeeting: (_) {},
      onNewMeeting: () {},
      onClose: () {},
    );

    testWidgets('titles the days Today, Tomorrow and by weekday', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        view([
          _meeting('a', DateTime(2026, 11, 26, 23)),
          _meeting('b', DateTime(2026, 11, 27, 9)),
          _meeting('c', DateTime(2026, 11, 28, 9)),
        ]),
      );
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('TOMORROW'), findsOneWidget);
      expect(find.text('SATURDAY, NOV 28'), findsOneWidget);
    });

    testWidgets('an all-day event reads All day in place of its times', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        view([
          Meeting(
            id: 'holiday',
            subject: 'Holiday',
            organizer: 'Ada',
            start: DateTime(2026, 11, 26),
            end: DateTime(2026, 11, 27),
            responseStatus: MeetingResponse.accepted,
            hasConflict: false,
            isAllDay: true,
          ),
        ]),
      );
      expect(find.text('Holiday'), findsOneWidget);
      expect(find.text('All day'), findsOneWidget);
      expect(find.textContaining('12:00'), findsNothing);
    });

    testWidgets('marks conflicts and answers a needs-reply meeting', (
      tester,
    ) async {
      MeetingResponse? answered;
      await pumpScreen(
        tester,
        view(
          [
            _meeting(
              'a',
              DateTime(2026, 11, 26, 23),
              status: MeetingResponse.notResponded,
            ),
          ],
          conflictIds: {'a'},
          onRespond: (_, response) => answered = response,
        ),
      );
      expect(find.text('Needs reply'), findsOneWidget);
      expect(find.byTooltip('Overlaps another meeting'), findsOneWidget);

      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(answered, MeetingResponse.accepted);
    });

    testWidgets('says so when nothing is scheduled', (tester) async {
      await pumpScreen(tester, view([]));
      expect(
        find.text('Nothing scheduled in the next 7 days.'),
        findsOneWidget,
      );
    });
  });
}
