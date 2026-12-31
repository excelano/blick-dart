// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/summary/bulk_actions_menu.dart';
import 'package:blick_desktop/ui/summary/chat_menu.dart';
import 'package:blick_desktop/ui/summary/chat_row.dart';
import 'package:blick_desktop/ui/summary/email_menu.dart';
import 'package:blick_desktop/ui/summary/email_row.dart';
import 'package:blick_desktop/ui/summary/inbox_banners.dart';
import 'package:blick_desktop/ui/summary/presence_menu.dart';
import 'package:blick_desktop/ui/summary/status_message_dialog.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'summary_test_support.dart';

void main() {
  Widget row(
    Email email, {
    bool isStarred = false,
    DateTime? reminder,
    Meeting? matchingMeeting,
    ValueChanged<EmailAction>? onAction,
    void Function(ReminderPreset, DateTime)? onRemind,
    ValueChanged<MeetingResponse>? onRsvp,
  }) => EmailRow(
    email: email,
    now: testNow,
    isStarred: isStarred,
    reminder: reminder,
    matchingMeeting: matchingMeeting,
    onTap: () {},
    onRsvp: onRsvp ?? (_) {},
    onConflictTap: () {},
    onAction: onAction ?? (_) {},
    onRemind: onRemind ?? (_, _) {},
  );

  FontWeight? weightOf(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style?.fontWeight;

  group('EmailRow', () {
    testWidgets('unread is bold, read is regular', (tester) async {
      await pumpWidget(tester, row(emailWith()));
      expect(weightOf(tester, 'Grace Hopper'), FontWeight.w600);
      await pumpWidget(tester, row(emailWith(isRead: true)));
      expect(weightOf(tester, 'Grace Hopper'), FontWeight.w400);
    });

    testWidgets('shows flag, star and reminder indicators', (tester) async {
      await pumpWidget(tester, row(emailWith()));
      expect(find.byIcon(Icons.flag), findsNothing);
      expect(find.byIcon(Icons.star), findsNothing);

      await pumpWidget(
        tester,
        row(
          emailWith(isFlagged: true),
          isStarred: true,
          reminder: testNow.add(const Duration(hours: 1)),
        ),
      );
      expect(find.byIcon(Icons.flag), findsOneWidget);
      expect(find.byIcon(Icons.star), findsOneWidget);
      expect(find.byIcon(Icons.notifications_active), findsOneWidget);
    });

    testWidgets('right-click offers the email and reminder entries', (
      tester,
    ) async {
      final chosen = <EmailAction>[];
      await pumpWidget(
        tester,
        row(
          emailWith(),
          reminder: testNow.add(const Duration(hours: 1)),
          onAction: chosen.add,
        ),
      );
      await tester.tap(
        find.text('Quarterly numbers'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      for (final entry in [
        'Mark read',
        'Flag',
        'Star sender',
        'Archive',
        'Move to…',
        'Delete',
        'Cancel reminder',
      ]) {
        expect(find.text(entry), findsOneWidget, reason: entry);
      }
      expect(find.textContaining('In 1 hour'), findsOneWidget);
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      expect(chosen, [EmailAction.archive]);
    });

    testWidgets('choosing a reminder preset reports its time', (tester) async {
      ReminderPreset? preset;
      DateTime? at;
      await pumpWidget(
        tester,
        row(
          emailWith(),
          onRemind: (p, d) {
            preset = p;
            at = d;
          },
        ),
      );
      await tester.tap(
        find.text('Quarterly numbers'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('In 1 hour'));
      await tester.pumpAndSettle();
      expect(preset, ReminderPreset.inOneHour);
      expect(at, testNow.add(const Duration(hours: 1)));
    });

    testWidgets('hovering reveals mark read and flag buttons', (tester) async {
      final chosen = <EmailAction>[];
      await pumpWidget(tester, row(emailWith(), onAction: chosen.add));
      expect(find.byTooltip('Mark read'), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('Quarterly numbers')));
      await tester.pump();
      await tester.tap(find.byTooltip('Mark read'));
      await tester.tap(find.byTooltip('Flag'));
      expect(chosen, [EmailAction.markRead, EmailAction.flag]);
    });

    testWidgets('right-click offers reply, forward, copy and bulk entries', (
      tester,
    ) async {
      final chosen = <EmailAction>[];
      await pumpWidget(
        tester,
        EmailRow(
          email: emailWith(),
          now: testNow,
          senderUnreadCount: 3,
          subjectUnreadCount: 2,
          onTap: () {},
          onRsvp: (_) {},
          onConflictTap: () {},
          onAction: chosen.add,
          onRemind: (_, _) {},
        ),
      );
      await tester.tap(
        find.text('Quarterly numbers'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      for (final entry in [
        'Reply',
        'Forward',
        'Copy sender address',
        'Mark read: 3 from this sender',
        'Mark read: 2 with this subject',
      ]) {
        expect(find.text(entry), findsOneWidget, reason: entry);
      }
      await tester.tap(find.text('Mark read: 3 from this sender'));
      await tester.pumpAndSettle();
      expect(chosen, [EmailAction.markSenderRead]);
    });

    testWidgets('the bulk entries are hidden for a single message', (
      tester,
    ) async {
      await pumpWidget(tester, row(emailWith()));
      await tester.tap(
        find.text('Quarterly numbers'),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(find.text('Reply'), findsOneWidget);
      expect(find.textContaining('from this sender'), findsNothing);
      expect(find.textContaining('with this subject'), findsNothing);
    });

    testWidgets('the row buttons stay in the semantics tree', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWidget(tester, row(emailWith()));
      expect(
        tester.getSemantics(find.byTooltip('More actions')).tooltip,
        'More actions',
      );
      handle.dispose();
    });

    testWidgets('an invitation with no matching event reads Removed', (
      tester,
    ) async {
      await pumpWidget(
        tester,
        row(
          emailWith(
            meetingMessageType: 'meetingRequest',
            meetingStart: testNow.add(const Duration(hours: 3)),
            meetingEnd: testNow.add(const Duration(hours: 4)),
          ),
        ),
      );
      expect(find.text('Removed'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('an all-day invitation reads all day', (tester) async {
      final today = DateTime(testNow.year, testNow.month, testNow.day);
      await pumpWidget(
        tester,
        row(
          emailWith(
            meetingMessageType: 'meetingRequest',
            meetingStart: today,
            meetingEnd: DateTime(today.year, today.month, today.day + 1),
            meetingIsAllDay: true,
          ),
        ),
      );
      expect(find.text('Today, all day'), findsOneWidget);
    });

    testWidgets('an unanswered invitation shows RSVP buttons', (tester) async {
      MeetingResponse? got;
      await pumpWidget(
        tester,
        row(
          emailWith(
            meetingMessageType: 'meetingRequest',
            meetingStart: testNow.add(const Duration(hours: 3)),
            meetingEnd: testNow.add(const Duration(hours: 4)),
          ),
          matchingMeeting: meetingAt(
            const Duration(hours: 3),
            status: MeetingResponse.notResponded,
          ),
          onRsvp: (r) => got = r,
        ),
      );
      await tester.tap(find.text('Maybe'));
      expect(got, MeetingResponse.tentativelyAccepted);
    });
  });

  group('ChatRow', () {
    ChatMessage chat({bool isRead = false, List<String> others = const []}) =>
        ChatMessage(
          chatId: 'c1',
          topic: '',
          from: 'Linus',
          preview: 'lunch?',
          sent: testNow.subtract(const Duration(hours: 2)),
          otherParticipants: others,
          webUrl: 'https://teams.example/chat',
          isRead: isRead,
        );

    testWidgets('shows sender, age and preview', (tester) async {
      await pumpWidget(
        tester,
        ChatRow(chat: chat(), now: testNow, onTap: () {}, onAction: (_) {}),
      );
      expect(find.text('Linus'), findsOneWidget);
      expect(find.text('2 hours ago'), findsOneWidget);
      expect(find.text('lunch?'), findsOneWidget);
    });

    testWidgets('right-click opens the chat menu and reports a choice', (
      tester,
    ) async {
      final chosen = <ChatAction>[];
      await pumpWidget(
        tester,
        ChatRow(chat: chat(), now: testNow, onTap: () {}, onAction: chosen.add),
      );
      await tester.tap(find.text('lunch?'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      for (final entry in [
        'Reply',
        'Mark read',
        'Open in Teams',
        'Copy chat link',
      ]) {
        expect(find.text(entry), findsOneWidget, reason: entry);
      }
      await tester.tap(find.text('Open in Teams'));
      await tester.pumpAndSettle();
      expect(chosen, [ChatAction.openInTeams]);
    });

    testWidgets('the more button carries the chat menu', (tester) async {
      await pumpWidget(
        tester,
        ChatRow(chat: chat(), now: testNow, onTap: () {}, onAction: (_) {}),
      );
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      expect(find.text('Copy chat link'), findsOneWidget);
    });

    test('a legacy chat has no reply or Teams entries', () {
      final legacy = ChatMessage(
        chatId: null,
        topic: '',
        from: 'Linus',
        preview: 'x',
        sent: testNow,
        otherParticipants: const [],
        webUrl: null,
      );
      expect(chatActionsFor(legacy), {ChatAction.markRead});
    });

    testWidgets('lists participants of a group chat', (tester) async {
      await pumpWidget(
        tester,
        ChatRow(
          chat: chat(others: ['Ann', 'Bo']),
          now: testNow,
          onTap: () {},
          onAction: (_) {},
        ),
      );
      expect(find.text('with Ann, Bo'), findsOneWidget);
    });
  });

  group('banners', () {
    testWidgets('error banner renders and dismisses', (tester) async {
      var dismissed = 0;
      await pumpWidget(
        tester,
        InboxBanners(
          message: 'Could not archive',
          isError: true,
          onDismissMessage: () => dismissed++,
        ),
      );
      expect(find.text('Could not archive'), findsOneWidget);
      await tester.tap(find.byTooltip('Dismiss error'));
      expect(dismissed, 1);
    });

    testWidgets('undo banner renders and calls back', (tester) async {
      var undone = 0;
      var dismissed = 0;
      await pumpWidget(
        tester,
        InboxBanners(
          undoSummary: 'Archived 1 email',
          onUndo: () => undone++,
          onDismissUndo: () => dismissed++,
        ),
      );
      expect(find.text('Archived 1 email'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.tap(find.byTooltip('Dismiss undo'));
      expect((undone, dismissed), (1, 1));
    });
  });

  group('presence and status', () {
    testWidgets('the presence menu lists states and reports a choice', (
      tester,
    ) async {
      Presence? chosen;
      var outOfOffice = 0;
      await pumpWidget(
        tester,
        PresenceMenu(
          presence: Presence.busy,
          isOutOfOffice: false,
          onSelect: (p) => chosen = p,
          onSelectOutOfOffice: () => outOfOffice++,
        ),
      );
      await tester.tap(find.byTooltip('Presence: Busy'));
      await tester.pumpAndSettle();
      expect(find.text('Out of office'), findsOneWidget);
      expect(find.text('Reset to auto'), findsOneWidget);
      await tester.tap(find.text('Away'));
      await tester.pumpAndSettle();
      expect(chosen, Presence.away);

      await tester.tap(find.byTooltip('Presence: Busy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Out of office'));
      expect(outOfOffice, 1);
    });

    testWidgets('the status dialog saves and clears', (tester) async {
      String? saved;
      var cleared = 0;
      await pumpWidget(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showStatusMessageDialog(
              context,
              initialMessage: 'In a meeting',
              onSave: (m) => saved = m,
              onClear: () => cleared++,
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Out for lunch');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved, 'Out for lunch');

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(cleared, 1);
    });
  });

  group('BulkActionsMenu', () {
    testWidgets('offers counts for what is visible', (tester) async {
      BulkAction? chosen;
      await pumpWidget(
        tester,
        BulkActionsMenu(
          emails: [emailWith(), emailWith(isFlagged: true)],
          totalUnread: 30,
          isShowingAll: false,
          isExternalSender: (email) =>
              !email.fromAddress.endsWith('@corp.example'),
          isBusy: false,
          onSelected: (a) => chosen = a,
        ),
      );
      await tester.tap(find.byTooltip('Bulk email actions'));
      await tester.pumpAndSettle();
      expect(find.text('Mark read: 2 visible'), findsOneWidget);
      expect(find.text('Mark read: 2 external senders'), findsOneWidget);
      expect(find.text('Flag 1'), findsOneWidget);
      expect(find.text('Unflag 1'), findsOneWidget);
      expect(find.text('Show all 30'), findsOneWidget);
      expect(find.textContaining('meeting notice'), findsNothing);
      await tester.tap(find.text('Show all 30'));
      await tester.pumpAndSettle();
      expect(chosen, BulkAction.showAll);
    });
  });
}
