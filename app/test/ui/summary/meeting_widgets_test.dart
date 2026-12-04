// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/ui/brand.dart';
import 'package:blick_desktop/ui/summary/later_meeting_row.dart';
import 'package:blick_desktop/ui/summary/meeting_card.dart';
import 'package:blick_desktop/ui/summary/meeting_menu.dart';
import 'package:blick_desktop/ui/summary/rsvp_buttons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'summary_test_support.dart';

void main() {
  Widget card(
    Meeting meeting, {
    ValueChanged<MeetingResponse>? onRsvp,
    ValueChanged<MeetingAction>? onAction,
  }) => MeetingCard(
    meeting: meeting,
    now: testNow,
    onJoin: () {},
    onRsvp: onRsvp ?? (_) {},
    onConflictTap: () {},
    onAction: onAction ?? (_) {},
  );

  Color countdownColor(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  group('MeetingCard countdown', () {
    testWidgets('shows minutes away in the accent color', (tester) async {
      await pumpWidget(tester, card(meetingAt(const Duration(minutes: 20))));
      expect(find.text('in 20 min'), findsOneWidget);
      expect(countdownColor(tester, 'in 20 min'), isNot(Brand.warning));
    });

    testWidgets('reads soon and turns orange within 3 minutes', (tester) async {
      await pumpWidget(tester, card(meetingAt(const Duration(minutes: 2))));
      expect(find.text('soon'), findsOneWidget);
      expect(countdownColor(tester, 'soon'), Brand.warning);
    });

    testWidgets('reads now and stays orange once started', (tester) async {
      await pumpWidget(tester, card(meetingAt(const Duration(minutes: -5))));
      expect(find.text('now'), findsOneWidget);
      expect(countdownColor(tester, 'now'), Brand.warning);
    });

    testWidgets('shows the organizer and the conflict warning', (tester) async {
      await pumpWidget(
        tester,
        card(meetingAt(const Duration(hours: 1), hasConflict: true)),
      );
      expect(find.text('with Ada Lovelace'), findsOneWidget);
      expect(find.text('Overlaps another meeting'), findsOneWidget);
    });
  });

  group('RSVP', () {
    testWidgets('the three buttons report their responses', (tester) async {
      final got = <MeetingResponse>[];
      await pumpWidget(
        tester,
        card(
          meetingAt(
            const Duration(hours: 1),
            status: MeetingResponse.notResponded,
          ),
          onRsvp: got.add,
        ),
      );
      await tester.tap(find.text('Accept'));
      await tester.tap(find.text('Maybe'));
      await tester.tap(find.text('Decline'));
      expect(got, [
        MeetingResponse.accepted,
        MeetingResponse.tentativelyAccepted,
        MeetingResponse.declined,
      ]);
    });

    testWidgets('an answered meeting shows its pill instead', (tester) async {
      await pumpWidget(
        tester,
        card(
          meetingAt(const Duration(hours: 1), status: MeetingResponse.accepted),
        ),
      );
      expect(find.byType(RespondedPill), findsOneWidget);
      expect(find.text('Accepted'), findsOneWidget);
      expect(find.text('Maybe'), findsNothing);
    });
  });

  group('menus', () {
    testWidgets('right-click on the card opens the meeting menu', (
      tester,
    ) async {
      final chosen = <MeetingAction>[];
      await pumpWidget(
        tester,
        card(
          meetingAt(
            const Duration(hours: 1),
            status: MeetingResponse.notResponded,
            hasConflict: true,
          ),
          onAction: chosen.add,
        ),
      );
      await tester.tap(find.text('Planning'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      for (final entry in [
        'Resolve conflict',
        'Accept',
        'Tentative',
        'Decline',
        'Copy join link',
        'Copy organizer email',
      ]) {
        expect(find.text(entry), findsAtLeastNWidgets(1), reason: entry);
      }
      expect(find.text('Delete'), findsNothing);
      await tester.tap(find.text('Copy join link'));
      await tester.pumpAndSettle();
      expect(chosen, [MeetingAction.copyJoinLink]);
    });

    testWidgets('the more button carries the same menu', (tester) async {
      await pumpWidget(tester, card(meetingAt(const Duration(hours: 1))));
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Copy join link'), findsOneWidget);
    });

    test('Delete replaces Decline once declined or for an organizer', () {
      final declined = meetingActionsFor(
        meetingAt(const Duration(hours: 1), status: MeetingResponse.declined),
      );
      expect(declined, contains(MeetingAction.delete));
      expect(declined, isNot(contains(MeetingAction.decline)));
      final answerable = meetingActionsFor(meetingAt(const Duration(hours: 1)));
      expect(answerable, isNot(contains(MeetingAction.delete)));
    });
  });

  group('LaterMeetingRow', () {
    Widget row(Meeting meeting, {bool isPast = false, VoidCallback? onJoin}) =>
        LaterMeetingRow(
          meeting: meeting,
          now: testNow,
          isPast: isPast,
          onJoin: onJoin ?? () {},
          onConflictTap: () {},
          onAction: (_) {},
        );

    testWidgets('marks an unanswered invitation', (tester) async {
      await pumpWidget(
        tester,
        row(
          meetingAt(
            const Duration(hours: 2),
            status: MeetingResponse.notResponded,
          ),
        ),
      );
      expect(find.text('Needs reply'), findsOneWidget);
    });

    testWidgets('no pill for a past meeting; tapping joins', (tester) async {
      var joined = 0;
      await pumpWidget(
        tester,
        row(
          meetingAt(
            const Duration(hours: -3),
            status: MeetingResponse.notResponded,
          ),
          isPast: true,
          onJoin: () => joined++,
        ),
      );
      expect(find.text('Needs reply'), findsNothing);
      await tester.tap(find.text('Planning'));
      expect(joined, 1);
    });

    Future<void> pumpAtWidth(WidgetTester tester, double width) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BlickApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: LaterMeetingRow(
                  meeting: meetingAt(
                    const Duration(hours: 2),
                    status: MeetingResponse.notResponded,
                    hasConflict: true,
                    subject: 'Licensing true-up',
                  ),
                  now: testNow,
                  accountLabel: 'northwind',
                  onJoin: () {},
                  onConflictTap: () {},
                  onAction: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('on a phone the subject gets a line of its own', (
      tester,
    ) async {
      await pumpAtWidth(tester, 411);
      final subject = tester.getRect(find.text('Licensing true-up'));
      final tag = tester.getRect(find.text('northwind'));
      expect(subject.top, greaterThanOrEqualTo(tag.bottom));
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('Licensing true-up'))
            .didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('in a wide list the row stays on one line', (tester) async {
      await pumpAtWidth(tester, 600);
      final subject = tester.getRect(find.text('Licensing true-up'));
      final tag = tester.getRect(find.text('northwind'));
      expect(subject.center.dy, closeTo(tag.center.dy, 1));
    });

    testWidgets('a meeting without a join link is not tappable', (
      tester,
    ) async {
      var joined = 0;
      await pumpWidget(
        tester,
        row(
          meetingAt(const Duration(hours: 2), joinUrl: null),
          onJoin: () => joined++,
        ),
      );
      await tester.tap(find.text('Planning'));
      expect(joined, 0);
    });
  });

  group('RsvpRow', () {
    Future<void> pumpRow(WidgetTester tester, double width) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BlickApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: RsvpRow(onRsvp: (_) {}),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a narrow row keeps the words and drops the icons', (
      tester,
    ) async {
      await pumpRow(tester, 244);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
    });

    testWidgets('a wide row shows icons and words', (tester) async {
      await pumpRow(tester, 400);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
    });
  });
}
