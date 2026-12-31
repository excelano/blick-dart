// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/ui/meeting/availability_list.dart';
import 'package:blick_desktop/ui/summary/email_menu.dart';
import 'package:blick_desktop/ui/summary/summary_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/accounts.dart';
import 'summary_test_support.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  late AppController controller;
  late SummaryActions actions;

  late List<String> sentBy;
  late Map<String, Completer<void>> holdBodies;

  Future<void> open(
    List<String> domains, {
    bool viewAll = false,
    bool sharedEvent = false,
  }) async {
    final accounts = await loadAccounts([
      for (final domain in domains) testAccount(domain),
    ], viewAll: viewAll);
    sentBy = [];
    holdBodies = {};
    controller = startController(
      accounts,
      now: testNow,
      graph: (session) => sharedEvent
          ? _SharedEventGraph(session.account.id, sentBy)
          : _RecordingGraph(
              session.account.id,
              sentBy,
              beforeBody: () => holdBodies[session.account.id]?.future,
            ),
    );
    actions = SummaryActions(controller);
  }

  /// Pumps an empty screen to push from, and returns its context.
  Future<BuildContext> screen(WidgetTester tester) async {
    late BuildContext context;
    await pumpWidget(
      tester,
      Builder(
        builder: (built) {
          context = built;
          return const SizedBox();
        },
      ),
    );
    return context;
  }

  String label(String id) => controller.accounts.labelFor(id)!;

  Finder field(String label) => find.descendant(
    of: find.byKey(ValueKey(label)),
    matching: find.byType(TextField),
  );

  Future<void> chooseSender(WidgetTester tester, String from, String to) async {
    await tester.tap(find.text(label(from)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label(to)).last);
    await tester.pumpAndSettle();
  }

  Future<void> composeNewEmail(WidgetTester tester) async {
    await tester.tap(find.text(_l10n.composeChannelEmail));
    await tester.pumpAndSettle();
    await tester.enterText(field(_l10n.composeTo), 'ada@example.com');
    await tester.enterText(find.byKey(const ValueKey('body')), 'hello');
    await tester.pump();
  }

  Future<void> send(WidgetTester tester) async {
    await tester.tap(find.text(_l10n.composeSend));
    await tester.pumpAndSettle();
  }

  Email emailOf(String accountId) {
    final workday = controller.workday!;
    return workday.summary!.emails.firstWhere(
      (email) => workday.accountIdOfEmail(email.id) == accountId,
    );
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
  }

  testWidgets('a new message suggests the people the chosen account writes '
      'to', (tester) async {
    await open([northwind, tailspin], viewAll: true);
    final context = await screen(tester);
    actions.compose(context);
    await tester.pumpAndSettle();
    await tester.enterText(field(_l10n.composeTo), 'zel');
    await tester.pumpAndSettle();
    expect(find.text('Zelda of $northwind'), findsOneWidget);

    await chooseSender(tester, northwind, tailspin);
    await tester.enterText(field(_l10n.composeTo), 'zeld');
    await tester.pumpAndSettle();
    expect(find.text('Zelda of $tailspin'), findsOneWidget);
    expect(find.text('Zelda of $northwind'), findsNothing);
    await finish(tester);
  });

  testWidgets('a link with another scheme is refused with a note', (
    tester,
  ) async {
    await open([northwind]);
    await tester.pump();
    actions.openLink(Uri.parse('file:///etc/passwd'));
    expect(controller.inbox!.transientMessage?.text, _l10n.linkNotOpened);
    await finish(tester);
  });

  testWidgets('a malformed join link shows a note instead of throwing', (
    tester,
  ) async {
    await open([northwind]);
    await tester.pump();
    actions.join(meetingAt(Duration.zero, joinUrl: 'https://[teams'));
    expect(controller.inbox!.transientMessage?.text, _l10n.linkNotOpened);
    await finish(tester);
  });

  testWidgets('a pushed screen stays clear of the system bars at the '
      'bottom', (tester) async {
    await open([northwind]);
    tester.view.padding = const FakeViewPadding(bottom: 63);
    addTearDown(tester.view.resetPadding);
    final context = await screen(tester);
    unawaited(
      actions.pushScreen<void>(
        context,
        (context) => const Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: Text('Reply')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final viewHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final inset = 63 / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(find.text('Reply')).dy, viewHeight - inset);
    await finish(tester);
  });

  testWidgets('presence and Out of Office reach every account', (tester) async {
    await open([northwind, tailspin]);
    await tester.pump();
    Inbox inboxOf(String id) => controller.openInboxes
        .firstWhere((open) => open.session.account.id == id)
        .inbox;

    actions.setPresence(Presence.busy);
    await tester.pump();
    expect(inboxOf(northwind).currentPresence, Presence.busy);
    expect(inboxOf(tailspin).currentPresence, Presence.busy);

    actions.toggleOutOfOffice();
    await tester.pump();
    expect(inboxOf(northwind).isOutOfOffice, isTrue);
    expect(inboxOf(tailspin).isOutOfOffice, isTrue);

    await finish(tester);
  });

  group('sender', () {
    testWidgets('the composer offers a sender only in the merged view', (
      tester,
    ) async {
      await open([northwind, tailspin]);
      var context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.fromAccount), findsNothing);
      await finish(tester);

      await open([northwind, tailspin], viewAll: true);
      context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.fromAccount), findsOneWidget);
      expect(find.text(label(northwind)), findsOneWidget);
      await finish(tester);
    });

    testWidgets('a new email from the merged view sends from the chosen '
        'account', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      await chooseSender(tester, northwind, tailspin);
      await composeNewEmail(tester);
      await send(tester);
      expect(sentBy, ['sendMail $tailspin']);
      await finish(tester);
    });

    testWidgets('the last sender is remembered', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      await chooseSender(tester, northwind, tailspin);
      await composeNewEmail(tester);
      await send(tester);
      expect(controller.settings.lastSenderAccount, tailspin);

      actions.compose(context);
      await tester.pumpAndSettle();
      expect(find.text(label(tailspin)), findsOneWidget);
      expect(find.text(label(northwind)), findsNothing);
      await finish(tester);
    });

    testWidgets('a sender signed out before Send keeps the draft and sends '
        'from no other account', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      await chooseSender(tester, northwind, tailspin);
      await composeNewEmail(tester);
      controller.accounts.sessions
          .firstWhere((session) => session.account.id == tailspin)
          .signInRequired();
      await tester.pump();
      await send(tester);
      expect(sentBy, isEmpty);
      expect(find.textContaining('SignInRequired'), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('switching sender reloads suggestions and free/busy', (
      tester,
    ) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.openNewMeeting(context);
      await tester.pumpAndSettle();
      final attendees = find.widgetWithText(TextField, _l10n.attendees);
      await tester.tap(attendees);
      await tester.enterText(attendees, 'hannah');
      await tester.pump();
      expect(find.text('Hannah Brooks'), findsNothing);

      await chooseSender(tester, northwind, tailspin);
      await tester.tap(attendees);
      await tester.pump();
      expect(find.text('Hannah Brooks'), findsOneWidget);

      await tester.enterText(attendees, 'ada@example.com');
      await tester.pump(const Duration(seconds: 1));
      expect(sentBy, ['schedules $tailspin']);

      await chooseSender(tester, tailspin, northwind);
      await tester.pump();
      expect(sentBy, ['schedules $tailspin', 'schedules $northwind']);
      await finish(tester);
    });

    testWidgets('a new meeting from the chosen account is created on it '
        'only', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.openNewMeeting(context);
      await tester.pumpAndSettle();
      await chooseSender(tester, northwind, tailspin);
      await tester.enterText(
        find.widgetWithText(TextField, _l10n.meetingTitle),
        'Sync',
      );
      await tester.pump();
      await tester.tap(find.text(_l10n.save));
      await tester.pumpAndSettle();
      expect(sentBy, ['createMeeting $tailspin']);
      await finish(tester);
    });

    testWidgets('a new chat from the chosen account starts on it only', (
      tester,
    ) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.compose(context);
      await tester.pumpAndSettle();
      await chooseSender(tester, northwind, tailspin);
      await tester.tap(find.text(_l10n.composeChannelChat));
      await tester.pumpAndSettle();
      await tester.enterText(field(_l10n.composeTo), 'ada@example.com');
      await tester.enterText(find.byKey(const ValueKey('body')), 'quick one');
      await tester.pump();
      await send(tester);
      expect(sentBy, ['createChat $tailspin']);
      await finish(tester);
    });

    testWidgets('a sender signed out shows no identity of another account', (
      tester,
    ) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.openNewMeeting(context);
      await tester.pumpAndSettle();
      final attendees = find.widgetWithText(TextField, _l10n.attendees);
      await tester.tap(attendees);
      await tester.enterText(attendees, 'elena');
      await tester.pump();
      expect(find.text('Elena Fischer'), findsOneWidget);

      await chooseSender(tester, northwind, tailspin);
      controller.accounts.sessions
          .firstWhere((session) => session.account.id == tailspin)
          .signInRequired();
      await tester.pump();
      await tester.tap(attendees);
      await tester.pump();
      expect(find.text('Elena Fischer'), findsNothing);
      await finish(tester);
    });

    testWidgets("switching sender drops the previous sender's free/busy", (
      tester,
    ) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.openNewMeeting(context);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, _l10n.attendees),
        'ada@example.com',
      );
      await tester.pump(const Duration(seconds: 1));
      final list = find.byType(AvailabilityList);
      expect(tester.widget<AvailabilityList>(list).schedules, isNotEmpty);

      controller.accounts.sessions
          .firstWhere((session) => session.account.id == tailspin)
          .signInRequired();
      await tester.pump();
      await chooseSender(tester, northwind, tailspin);
      expect(tester.widget<AvailabilityList>(list).schedules, isEmpty);
      await finish(tester);
    });

    testWidgets("a reply in the merged view goes from the email's account "
        'without asking', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.replyToEmail(context, emailOf(tailspin));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.fromAccount), findsNothing);
      await tester.tap(find.text(_l10n.composeChannelEmail));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('body')), 'thanks');
      await send(tester);
      expect(sentBy, ['replyAll $tailspin', 'markEmailRead $tailspin']);
      await finish(tester);
    });

    testWidgets("email to chat starts the chat from the email's account", (
      tester,
    ) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      actions.replyToEmail(context, emailOf(tailspin));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.composeChannelChat));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.fromAccount), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('body')), 'quick one');
      await send(tester);
      expect(sentBy, ['createChat $tailspin']);
      await finish(tester);
    });
  });

  group('the owner of an item in the merged view', () {
    List<String> logged(String call) =>
        sentBy.where((entry) => entry.startsWith('$call ')).toList();

    testWidgets('an email whose body loads after a switch to another account '
        'is marked read on its own', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      await tester.pump();
      final email = emailOf(tailspin);
      final held = holdBodies[tailspin] = Completer<void>();

      final loading = actions.loadEmail(email);
      await tester.pump();
      await controller.accounts.view(northwind);
      await tester.pump();
      held.complete();
      await loading;
      await tester.pump();

      expect(logged('markEmailRead'), ['markEmailRead $tailspin']);
      await finish(tester);
    });

    testWidgets('a chat opened before a switch to another account is marked '
        'read on its own', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      await screen(tester);
      final workday = controller.workday!;
      final chat = workday.summary!.chats.firstWhere(
        (chat) => workday.accountIdOfChat(chat) == tailspin,
      );

      unawaited(actions.loadChat(chat));
      await controller.accounts.view(northwind);
      await tester.pump();
      await tester.pump();

      expect(logged('markChatRead'), ['markChatRead $tailspin']);
      await finish(tester);
    });

    testWidgets("unstarring an email's sender leaves the other account's "
        'star', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      final context = await screen(tester);
      final email = emailOf(tailspin);
      for (final (:inbox, session: _) in controller.openInboxes) {
        await inbox.starSender(
          displayName: email.from,
          address: email.fromAddress,
        );
      }

      actions.emailAction(context, email, EmailAction.unstarSender);
      await tester.pump();

      expect(controller.inboxFor(tailspin)!.starredSenders, isEmpty);
      expect(controller.inboxFor(northwind)!.starredSenders, isNotEmpty);
      await finish(tester);
    });

    testWidgets('an email no account holds shows no identity', (tester) async {
      await open([northwind, tailspin], viewAll: true);
      await tester.pump();

      expect(actions.userMailFor(emailWith()), isEmpty);
      expect(actions.userMailFor(emailOf(tailspin)), 'alex.morgan@$tailspin');
      await finish(tester);
    });
  });

  group('conflicts and agenda across accounts', () {
    Future<void> openWithConflict(WidgetTester tester) async {
      await open([northwind, tailspin], viewAll: true);
      await tester.pump();
    }

    Meeting meetingOf(String id) => controller.workday!.allKnownMeetings
        .firstWhere((meeting) => meeting.id == id);

    testWidgets('a conflict across accounts opens a dialog listing both, '
        'tagged', (tester) async {
      await openWithConflict(tester);
      final context = await screen(tester);
      final meeting = meetingOf('demo-mtg-1');
      expect(meeting.hasConflict, isTrue);
      actions.resolveConflict(context, meeting);
      await tester.pumpAndSettle();
      expect(find.text('Store Layout Planning'), findsOneWidget);
      expect(
        find.text('Portfolio Review — Steering Committee'),
        findsOneWidget,
      );
      expect(find.text(label(northwind)), findsOneWidget);
      expect(find.text(label(tailspin)), findsOneWidget);
      await finish(tester);
    });

    testWidgets("declining in the dialog goes to that meeting's account", (
      tester,
    ) async {
      await openWithConflict(tester);
      final context = await screen(tester);
      actions.resolveConflict(context, meetingOf('demo-mtg-1'));
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text('Store Layout Planning'),
        matching: find.byType(Column),
      );
      await tester.tap(
        find.descendant(of: card.first, matching: find.text('Decline')),
      );
      await tester.pumpAndSettle();
      final tailspinInbox = controller.inboxFor(tailspin)!;
      final northwindInbox = controller.inboxFor(northwind)!;
      expect(
        tailspinInbox.allKnownMeetings
            .firstWhere((meeting) => meeting.id == 'demo-mtg-21')
            .responseStatus,
        MeetingResponse.declined,
      );
      expect(
        northwindInbox.allKnownMeetings
            .firstWhere((meeting) => meeting.id == 'demo-mtg-1')
            .responseStatus,
        isNot(MeetingResponse.declined),
      );
      await finish(tester);
    });

    testWidgets("the agenda merges both accounts' days", (tester) async {
      await openWithConflict(tester);
      final context = await screen(tester);
      actions.openAgenda(context);
      await tester.pumpAndSettle();
      expect(find.text('Store Layout Planning'), findsOneWidget);
      expect(
        find.text('Portfolio Review — Steering Committee'),
        findsOneWidget,
      );
      expect(find.text(label(northwind)), findsWidgets);
      expect(find.text(label(tailspin)), findsWidgets);
      await finish(tester);
    });

    testWidgets('a meeting shared by two accounts is not offered as a '
        'conflict with itself', (tester) async {
      await open([northwind, tailspin], viewAll: true, sharedEvent: true);
      await tester.pump();
      final context = await screen(tester);
      final meeting = meetingOf('demo-mtg-1');
      expect(meeting.hasConflict, isFalse);
      actions.resolveConflict(context, meeting);
      await tester.pumpAndSettle();
      expect(find.text('Store Layout Planning'), findsNothing);
      await finish(tester);
    });
  });
}

/// The demo workday of the account [domain], noting every message and
/// meeting it sends and every free/busy it looks up in [log].
class _RecordingGraph extends DemoGraphApi {
  _RecordingGraph(this.domain, this.log, {this.beforeBody})
    : super(now: () => testNow, domain: domain, second: domain == tailspin);

  final String domain;
  final List<String> log;
  final Future<void>? Function()? beforeBody;

  @override
  Future<EmailContent> fetchEmailContent(String id) async {
    await beforeBody?.call();
    return super.fetchEmailContent(id);
  }

  @override
  Future<List<AddressBookEntry>> sentRecipients({int top = 100}) async => [
    AddressBookEntry(name: 'Zelda of $domain', address: 'zelda@$domain'),
  ];

  @override
  Future<void> markEmailRead(String id) async {
    log.add('markEmailRead $domain');
    await super.markEmailRead(id);
  }

  @override
  Future<void> markChatRead(String chatId) async {
    log.add('markChatRead $domain');
    await super.markChatRead(chatId);
  }

  @override
  Future<void> sendMail({
    required String subject,
    required String body,
    required List<String> to,
    required List<String> cc,
    required List<String> bcc,
    List<OutgoingAttachment> attachments = const [],
  }) async => log.add('sendMail $domain');

  @override
  Future<void> replyAllToEmail(
    String id,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async {
    log.add('replyAll $domain');
    await super.replyAllToEmail(id, comment, attachments: attachments);
  }

  @override
  Future<String> createChat(List<String> memberIdentities) {
    log.add('createChat $domain');
    return super.createChat(memberIdentities);
  }

  @override
  Future<String> createMeeting({
    required String subject,
    required String notes,
    required DateTime start,
    required DateTime end,
    required List<String> attendees,
    required bool teams,
  }) {
    log.add('createMeeting $domain');
    return super.createMeeting(
      subject: subject,
      notes: notes,
      start: start,
      end: end,
      attendees: attendees,
      teams: teams,
    );
  }

  @override
  Future<List<ScheduleInformation>> schedules(
    List<String> addresses, {
    required DateTime start,
    required DateTime end,
    required int interval,
  }) {
    log.add('schedules $domain');
    return super.schedules(
      addresses,
      start: start,
      end: end,
      interval: interval,
    );
  }
}

/// [_RecordingGraph] where the meetings northwind and tailspin overlap on
/// are two copies of one event.
class _SharedEventGraph extends _RecordingGraph {
  _SharedEventGraph(super.domain, super.log);

  static const _copies = {'demo-mtg-1', 'demo-mtg-21'};

  Meeting _shared(Meeting meeting) => _copies.contains(meeting.id)
      ? Meeting(
          id: meeting.id,
          subject: meeting.subject,
          organizer: meeting.organizer,
          organizerEmail: meeting.organizerEmail,
          start: meeting.start,
          end: meeting.end,
          joinUrl: meeting.joinUrl,
          responseStatus: meeting.responseStatus,
          hasConflict: false,
          iCalUId: 'shared',
        )
      : meeting;

  @override
  Future<({Meeting? next, List<Meeting> laterToday})> todaysMeetings() async {
    final found = await super.todaysMeetings();
    return (
      next: found.next == null ? null : _shared(found.next!),
      laterToday: [for (final meeting in found.laterToday) _shared(meeting)],
    );
  }

  @override
  Future<List<Meeting>> eventsInRange(DateTime start, DateTime end) async => [
    for (final meeting in await super.eventsInRange(start, end))
      _shared(meeting),
  ];
}
