// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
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

  Future<void> open(List<String> domains, {bool viewAll = false}) async {
    final accounts = await loadAccounts([
      for (final domain in domains) testAccount(domain),
    ], viewAll: viewAll);
    sentBy = [];
    controller = startController(
      accounts,
      now: testNow,
      graph: (session) => _RecordingGraph(session.account.id, sentBy),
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
      expect(sentBy, ['replyAll $tailspin']);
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
}

/// The demo workday of the account [domain], noting every message and
/// meeting it sends and every free/busy it looks up in [log].
class _RecordingGraph extends DemoGraphApi {
  _RecordingGraph(this.domain, this.log)
    : super(now: () => testNow, domain: domain, second: domain == tailspin);

  final String domain;
  final List<String> log;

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
