// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/meeting/availability_list.dart';
import 'package:blick_desktop/ui/meeting/conflict_dialog.dart';
import 'package:blick_desktop/ui/meeting/new_meeting_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../screen_test_support.dart';

final _now = DateTime(2026, 11, 26, 10, 10);

FreeBusy _view(String codes) => FreeBusy.fromView(
  start: DateTime(2026, 11, 26, 10, 30),
  interval: const Duration(minutes: 30),
  availabilityView: codes,
);

void main() {
  test('nextHalfHour rounds up and keeps an exact boundary', () {
    expect(
      nextHalfHour(DateTime(2026, 11, 26, 10, 10)),
      DateTime(2026, 11, 26, 10, 30),
    );
    expect(
      nextHalfHour(DateTime(2026, 11, 26, 10, 30)),
      DateTime(2026, 11, 26, 10, 30),
    );
    expect(
      nextHalfHour(DateTime(2026, 11, 26, 23, 40)),
      DateTime(2026, 11, 27),
    );
  });

  testWidgets('AvailabilityList shows each person with their status', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: AvailabilityList(
          currentUserMail: 'me@example.com',
          attendees: ['ann@example.com', 'bob@example.com', 'cy@example.com'],
          schedules: {
            'me@example.com': _view('0'),
            'ann@example.com': _view('2'),
            'bob@example.com': _view('1'),
          },
          start: DateTime(2026, 11, 26, 10, 30),
          end: DateTime(2026, 11, 26, 11),
          onFindTime: () {},
        ),
      ),
    );
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Busy'), findsOneWidget);
    expect(find.text('Tentative'), findsOneWidget);
    expect(find.text('No information'), findsOneWidget);
  });

  group('NewMeetingForm', () {
    testWidgets('loads availability after typing attendees, then creates', (
      tester,
    ) async {
      final loads = <List<String>>[];
      NewMeetingRequest? created;
      await pumpScreen(
        tester,
        NewMeetingForm(
          now: _now,
          currentUserMail: 'me@example.com',
          suggestions: const [
            AddressBookEntry(name: 'Ann Lee', address: 'ann@example.com'),
          ],
          loadAvailability: (attendees, start, end) async {
            loads.add(attendees);
            return {
              'me@example.com': _view('0'),
              'ann@example.com': _view('2'),
            };
          },
          onCreate: (request) async => created = request,
          onClose: () {},
        ),
      );
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Sync');
      await tester.tap(find.widgetWithText(TextField, 'Attendees'));
      await tester.enterText(find.widgetWithText(TextField, 'Attendees'), 'an');
      await tester.pump();
      await tester.tap(find.text('Ann Lee'));
      await tester.pump();
      expect(loads, isEmpty);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(loads, [
        ['ann@example.com'],
      ]);
      expect(find.text('Busy'), findsOneWidget);

      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(created?.subject, 'Sync');
      expect(created?.attendees, ['ann@example.com']);
      expect(created?.start, DateTime(2026, 11, 26, 10, 30));
      expect(created?.end, DateTime(2026, 11, 26, 11));
    });

    testWidgets('offers a sender, reloads free/busy on a switch, sends it', (
      tester,
    ) async {
      final loads = <List<String>>[];
      final chosen = <String>[];
      NewMeetingRequest? created;
      await pumpScreen(
        tester,
        NewMeetingForm(
          now: _now,
          currentUserMail: 'me@example.com',
          suggestions: const [],
          senders: const [
            (id: 'northwind', label: 'Northwind'),
            (id: 'tailspin', label: 'Tailspin'),
          ],
          initialSender: 'northwind',
          onSenderChanged: chosen.add,
          loadAvailability: (attendees, start, end) async {
            loads.add(attendees);
            return {};
          },
          onCreate: (request) async => created = request,
          onClose: () {},
        ),
      );
      expect(find.text('From'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Sync');
      await tester.enterText(
        find.widgetWithText(TextField, 'Attendees'),
        'ann@example.com',
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(loads, hasLength(1));

      await tester.tap(find.text('Northwind'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tailspin').last);
      await tester.pumpAndSettle();
      expect(chosen, ['tailspin']);
      expect(loads, hasLength(2));

      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(created?.sender, 'tailspin');
    });

    testWidgets('offers no sender with one account', (tester) async {
      await pumpScreen(
        tester,
        NewMeetingForm(
          now: _now,
          currentUserMail: 'me@example.com',
          suggestions: const [],
          senders: const [(id: 'northwind', label: 'Northwind')],
          initialSender: 'northwind',
          loadAvailability: (_, _, _) async => {},
          onCreate: (_) async {},
          onClose: () {},
        ),
      );
      expect(find.text('From'), findsNothing);
    });

    testWidgets('refuses an address that is not valid', (tester) async {
      await pumpScreen(
        tester,
        NewMeetingForm(
          now: _now,
          currentUserMail: 'me@example.com',
          suggestions: const [],
          loadAvailability: (_, _, _) async => {},
          onCreate: (_) async {},
          onClose: () {},
        ),
      );
      await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Sync');
      await tester.enterText(
        find.widgetWithText(TextField, 'Attendees'),
        'nobody',
      );
      await tester.pump();
      expect(find.text('Not an email address: nobody'), findsOneWidget);
      final save = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Save'),
      );
      expect(save.onPressed, isNull);
    });
  });

  testWidgets('ConflictDialog drops a declined meeting and reports it', (
    tester,
  ) async {
    Meeting meeting(String id, MeetingResponse status) => Meeting(
      id: id,
      subject: 'Meeting $id',
      organizer: 'Ada',
      start: DateTime(2026, 11, 26, 14),
      end: DateTime(2026, 11, 26, 15),
      responseStatus: status,
      hasConflict: false,
    );
    final answered = <String, MeetingResponse>{};
    final deleted = <String>[];
    await pumpScreen(
      tester,
      ConflictDialog(
        meetings: [
          meeting('a', MeetingResponse.accepted),
          meeting('b', MeetingResponse.organizer),
        ],
        onRespond: (m, response) => answered[m.id] = response,
        onDelete: (m) => deleted.add(m.id),
        onClose: () {},
      ),
    );
    expect(find.text('Meeting a'), findsOneWidget);
    expect(find.text('Meeting b'), findsOneWidget);

    await tester.tap(find.text('Decline'));
    await tester.pump();
    expect(answered, {'a': MeetingResponse.declined});
    expect(find.text('Meeting a'), findsNothing);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(deleted, ['b']);
    expect(find.text('Meeting b'), findsNothing);
  });
}
