// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart';
import 'package:timezone/timezone.dart' as tz;

import '../inbox/support.dart';

void main() {
  late DateTime now;
  late Inbox northwind;
  late Inbox tailspin;
  late MergedWorkday merged;

  Inbox inboxOver(GraphApi graph) => Inbox(
    graph: graph,
    notifier: FakeNotifier(),
    store: MemoryKeyValueStore(),
    now: () => now,
    delay: FakeDelay().call,
  );

  setUpAll(initializeTimeZones);

  setUp(() async {
    now = tz.TZDateTime(tz.getLocation('America/Chicago'), 2026, 11, 26, 9);
    northwind = inboxOver(
      DemoGraphApi(now: () => now, domain: 'northwind.example'),
    );
    tailspin = inboxOver(
      DemoGraphApi(now: () => now, domain: 'tailspin.example', second: true),
    );
    await northwind.refresh();
    await tailspin.refresh();
    merged = MergedWorkday([
      (accountId: 'northwind', inbox: northwind),
      (accountId: 'tailspin', inbox: tailspin),
    ], delay: FakeDelay().call);
  });

  tearDown(() => merged.dispose());

  test('mail and chats interleave newest first and totals sum', () {
    final first = northwind.summary!;
    final second = tailspin.summary!;
    final summary = merged.summary!;

    final emails = [...first.emails, ...second.emails]
      ..sort((a, b) => b.received.compareTo(a.received));
    expect(summary.emails.map((e) => e.id), emails.map((e) => e.id));
    expect(
      summary.emails.map((e) => e.id),
      isNot([...first.emails, ...second.emails].map((e) => e.id)),
    );
    final chats = [...first.chats, ...second.chats]
      ..sort((a, b) => b.sent.compareTo(a.sent));
    expect(summary.chats.map((c) => c.id), chats.map((c) => c.id));
    expect(
      summary.totalUnreadEmails,
      first.totalUnreadEmails + second.totalUnreadEmails,
    );
  });

  test('there is no summary until an account has one', () {
    final idle = MergedWorkday([
      (accountId: 'a', inbox: inboxOver(FakeGraph())),
      (accountId: 'b', inbox: inboxOver(FakeGraph())),
    ]);
    addTearDown(idle.dispose);
    expect(idle.summary, isNull);
  });

  test('the next meeting is the earliest across accounts', () {
    final reversed = MergedWorkday([
      (accountId: 'tailspin', inbox: tailspin),
      (accountId: 'northwind', inbox: northwind),
    ]);
    addTearDown(reversed.dispose);

    expect(reversed.currentMeeting(now)?.id, 'demo-mtg-1');
    expect(reversed.remainingLaterToday(now).map((m) => m.id), [
      'demo-mtg-21',
      'demo-mtg-2',
      'demo-mtg-8',
      'demo-mtg-22',
      'demo-mtg-3',
    ]);
  });

  test(
    "a meeting overlapping another account's meeting is marked on both",
    () async {
      await northwind.refreshAgenda();
      await tailspin.refreshAgenda();
      expect(northwind.currentMeeting(now)!.hasConflict, isFalse);
      expect(tailspin.currentMeeting(now)!.hasConflict, isFalse);

      expect(merged.currentMeeting(now)!.hasConflict, isTrue);
      final later = {for (final m in merged.remainingLaterToday(now)) m.id: m};
      expect(later['demo-mtg-21']!.hasConflict, isTrue);
      expect(later['demo-mtg-22']!.hasConflict, isFalse);
      expect(merged.meetingWithId('demo-mtg-21')!.hasConflict, isTrue);

      final agenda = merged.agendaMeetings;
      final starts = agenda.map((m) => m.start).toList();
      expect(starts, [...starts]..sort());
      expect(
        agenda.where((m) => m.hasConflict).map((m) => m.id),
        containsAll(['demo-mtg-1', 'demo-mtg-21']),
      );
      expect(
        merged.allKnownMeetings.where((m) => m.id == 'demo-mtg-21').single,
        isA<Meeting>().having((m) => m.hasConflict, 'hasConflict', isTrue),
      );
    },
  );

  test(
    'ownership finds the account that holds an email, a chat and a meeting',
    () {
      expect(merged.accountIdOfEmail('demo-mail-1'), 'northwind');
      expect(merged.accountIdOfEmail('demo-mail-21'), 'tailspin');
      expect(merged.accountIdOfEmail('nowhere'), isNull);

      final chats = merged.summary!.chats;
      final firstChat = chats.firstWhere((c) => c.chatId == 'demo-chat-1');
      final secondChat = chats.firstWhere((c) => c.chatId == 'demo-chat-21');
      expect(merged.accountIdOfChat(firstChat), 'northwind');
      expect(merged.accountIdOfChat(secondChat), 'tailspin');

      expect(merged.accountIdOfMeeting('demo-mtg-5'), 'northwind');
      expect(merged.accountIdOfMeeting('demo-mtg-22'), 'tailspin');
      expect(merged.accountIdOfMeeting('nowhere'), isNull);

      final invite = merged.summary!.emails.firstWhere((e) => e.isInvite);
      expect(merged.meetingMatching(invite)?.id, 'demo-mtg-5');
      expect(
        merged.isExternalSender(invite),
        northwind.isExternalSender(invite),
      );
    },
  );

  test('a chat held by two accounts belongs to the first', () async {
    final sent = DateTime(2026, 11, 26, 8);
    final first = inboxOver(FakeGraph()..chats = [chat('shared', sent: sent)]);
    final second = inboxOver(FakeGraph()..chats = [chat('shared', sent: sent)]);
    await first.refresh();
    await second.refresh();
    final both = MergedWorkday([
      (accountId: 'first', inbox: first),
      (accountId: 'second', inbox: second),
    ]);
    addTearDown(both.dispose);

    for (final shared in both.summary!.chats) {
      expect(both.accountIdOfChat(shared), 'first');
    }
  });

  test('a chat without a chat id is known by its row id', () async {
    final legacy = ChatMessage(
      id: 'legacy-row',
      chatId: null,
      topic: '',
      from: 'Pat',
      preview: 'Hello',
      sent: DateTime(2026, 11, 26, 8),
      otherParticipants: const [],
      webUrl: null,
    );
    final inbox = inboxOver(FakeGraph()..chats = [legacy]);
    await inbox.refresh();
    final single = MergedWorkday([(accountId: 'only', inbox: inbox)]);
    addTearDown(single.dispose);

    expect(single.accountIdOfChat(legacy), 'only');
  });

  test('an email read off the summary still belongs to its account', () async {
    final email = tailspin.summary!.emails.first;
    final chat = tailspin.summary!.chats.first;

    await merged.markRead(email.id);
    await merged.markChatRead(chat);

    expect(merged.summary!.emails.map((e) => e.id), isNot(contains(email.id)));
    expect(merged.accountIdOfEmail(email.id), 'tailspin');
    expect(merged.accountIdOfChat(chat), 'tailspin');
  });

  test('a rebuilt workday seeded with the remembered owners still owns an '
      'item, and drops a closed account', () async {
    final fromTailspin = tailspin.summary!.emails.first;
    final fromNorthwind = northwind.summary!.emails.first;
    await merged.markRead(fromTailspin.id);
    await merged.markRead(fromNorthwind.id);

    final rebuilt = MergedWorkday([
      (accountId: 'tailspin', inbox: tailspin),
    ], memory: merged.memory);
    addTearDown(rebuilt.dispose);

    expect(rebuilt.accountIdOfEmail(fromTailspin.id), 'tailspin');
    expect(rebuilt.accountIdOfEmail(fromNorthwind.id), isNull);
    expect(rebuilt.memory.emails.values.toSet(), {'tailspin'});
  });

  test('an owner remembered for an open account is kept; one for another '
      'account is not', () {
    merged
      ..rememberOwner('tailspin', emailId: 'mail-x', chatId: 'chat-x')
      ..rememberOwner('closed', emailId: 'mail-y');

    expect(merged.accountIdOfEmail('mail-x'), 'tailspin');
    expect(
      merged.accountIdOfChat(
        ChatMessage(
          id: 'row-x',
          chatId: 'chat-x',
          topic: '',
          from: 'Pat',
          preview: '',
          sent: now,
          otherParticipants: const [],
          webUrl: null,
        ),
      ),
      'tailspin',
    );
    expect(merged.accountIdOfEmail('mail-y'), isNull);
  });

  test('a change in any inbox notifies the merged workday', () async {
    var notified = 0;
    merged.addListener(() => notified++);

    await tailspin.markRead('demo-mail-21');

    expect(notified, greaterThan(0));
    expect(
      merged.summary!.emails.map((e) => e.id),
      isNot(contains('demo-mail-21')),
    );

    merged.dispose();
    final before = notified;
    northwind.showTransientMessage('Later', TransientKind.info);
    await tailspin.markRead('demo-mail-22');
    expect(notified, before);
  });

  test('the starred senders of every account show once, by name', () async {
    await tailspin.starSender(displayName: 'Zoe', address: 'zoe@x.example');
    await northwind.starSender(displayName: 'amy', address: 'amy@x.example');
    await northwind.starSender(displayName: 'Zoe', address: 'ZOE@x.example');
    await tailspin.starSender(displayName: 'Bo', address: 'bo@x.example');

    expect(merged.starredSenders.map((s) => s.address), [
      'amy@x.example',
      'bo@x.example',
      'zoe@x.example',
    ]);
  });

  test('the newest banner from any account or its own shows', () {
    northwind.showTransientMessage('From Northwind', TransientKind.info);
    tailspin.showTransientMessage('From Tailspin', TransientKind.error);
    expect(merged.transientMessage?.text, 'From Tailspin');

    merged.showTransientMessage('Merged', TransientKind.info);
    expect(merged.transientMessage?.text, 'Merged');

    northwind.showTransientMessage('Northwind again', TransientKind.info);
    expect(merged.transientMessage?.text, 'Northwind again');

    northwind.dismissTransientMessage();
    expect(merged.transientMessage?.text, 'Merged');

    merged.dismissTransientMessage();
    expect(merged.transientMessage, isNull);
  });

  group('acting', () {
    final at = DateTime(2026, 11, 26, 8);
    late FakeGraph northGraph;
    late FakeGraph tailGraph;
    late Inbox north;
    late Inbox tail;
    late MergedWorkday both;
    late List<String> signInNeeded;

    setUp(() async {
      northGraph = FakeGraph()
        ..emails = [
          email('n1', received: at),
          email('n2', received: at.subtract(const Duration(hours: 2))),
        ]
        ..chats = [chat('north-chat', sent: at)]
        ..next = meeting(
          'north-meeting',
          start: at.add(const Duration(hours: 3)),
          end: at.add(const Duration(hours: 4)),
        );
      tailGraph = FakeGraph()
        ..emails = [
          email('t1', received: at.subtract(const Duration(hours: 1))),
          email('t2', received: at.subtract(const Duration(hours: 3))),
        ]
        ..chats = [chat('tail-chat', sent: at)];
      north = inboxOver(northGraph);
      tail = inboxOver(tailGraph);
      await north.refresh();
      await tail.refresh();
      for (final graph in [northGraph, tailGraph]) {
        graph.calls.clear();
        graph.log.clear();
      }
      signInNeeded = [];
      both = MergedWorkday(
        [(accountId: 'north', inbox: north), (accountId: 'tail', inbox: tail)],
        delay: FakeDelay().call,
        onSignInRequired: signInNeeded.add,
      );
    });

    tearDown(() => both.dispose());

    test('marking an email read goes to its own account only', () async {
      await both.markRead('t1');

      expect(tailGraph.trace, contains('markEmailRead(t1)'));
      expect(northGraph.calls, isEmpty);
    });

    test('a single-item action reaches only its owner for an email, a chat and '
        'a meeting', () async {
      await both.markRead('n1');
      await both.markChatRead(
        both.summary!.chats.firstWhere((c) => c.chatId == 'tail-chat'),
      );
      await both.deleteMeeting('north-meeting');

      expect(
        northGraph.trace,
        containsAll(['markEmailRead(n1)', 'deleteEvent(north-meeting)']),
      );
      expect(northGraph.calls, isNot(contains('markChatRead')));
      expect(tailGraph.trace, contains('markChatRead(tail-chat)'));
      expect(
        tailGraph.calls,
        isNot(anyOf(contains('markEmailRead'), contains('deleteEvent'))),
      );
    });

    test('an action on an email no account holds fails without touching any '
        'account', () async {
      await expectLater(both.markRead('nowhere'), throwsStateError);
      await expectLater(both.fetchChatThread('nowhere'), throwsStateError);
      await expectLater(
        both.sendChatMessage('nowhere', 'Hello'),
        throwsStateError,
      );
      await expectLater(both.cancelReminder('nowhere'), throwsStateError);

      expect(northGraph.calls, isEmpty);
      expect(tailGraph.calls, isEmpty);
    });

    test(
      'mark all read fans out and one undo restores both accounts',
      () async {
        await both.markAllVisibleRead();

        expect(northGraph.trace, contains('batchMarkRead([n1, n2])'));
        expect(tailGraph.trace, contains('batchMarkRead([t1, t2])'));
        expect(both.pendingUndo?.summary, 'Marked 4 read');
        expect(both.pendingUndo?.count, 4);

        await both.performUndo();

        expect(northGraph.trace, contains('batchMarkUnread([n1, n2])'));
        expect(tailGraph.trace, contains('batchMarkUnread([t1, t2])'));
        expect(both.pendingUndo, isNull);
      },
    );

    test("a bulk action that fails on one account keeps the other's part "
        'undoable and reports the sign-in', () async {
      tailGraph.failures['batchMarkRead'] = const SignInRequired();

      await both.markAllVisibleRead();

      expect(signInNeeded, ['tail']);
      expect(northGraph.trace, contains('batchMarkRead([n1, n2])'));
      expect(both.pendingUndo?.summary, 'Marked 2 read');

      await both.performUndo();

      expect(northGraph.trace, contains('batchMarkUnread([n1, n2])'));
      expect(tailGraph.calls, isNot(contains('batchMarkUnread')));
    });

    test('a fan-out reports each sign-in and rethrows the first other '
        'failure after every account finishes', () async {
      northGraph.failures['eventsInRange'] = Exception('offline');
      tailGraph.failures['eventsInRange'] = const SignInRequired();

      await expectLater(both.refreshAgenda(), throwsException);

      expect(signInNeeded, ['tail']);
    });

    test('without a sign-in callback a fan-out rethrows the sign-in', () async {
      final unwatched = MergedWorkday([
        (accountId: 'north', inbox: north),
        (accountId: 'tail', inbox: tail),
      ]);
      addTearDown(unwatched.dispose);
      tailGraph.failures['eventsInRange'] = const SignInRequired();

      await expectLater(
        unwatched.refreshAgenda(),
        throwsA(isA<SignInRequired>()),
      );
    });

    test('an action needing sign-in reports its account and fails', () async {
      tailGraph.failures['markEmailRead'] = const SignInRequired();

      await expectLater(both.markRead('t1'), throwsA(isA<SignInRequired>()));

      expect(signInNeeded, ['tail']);
    });

    test('a later single action replaces the combined undo, and dismissing '
        'it leaves no older undo to surface', () async {
      await both.markAllVisibleRead();
      northGraph.emails = [email('n3', received: at)];
      await north.refresh();
      await both.archiveEmail(both.summary!.emails.single);

      expect(both.pendingUndo?.summary, 'Archived "Subject"');

      both.dismissUndo();

      expect(both.pendingUndo, isNull);
    });

    test(
      'undoing the combined action leaves no older undo to surface',
      () async {
        await both.archiveEmail(
          both.summary!.emails.firstWhere((e) => e.id == 'n2'),
        );
        await both.markAllVisibleRead();

        await both.performUndo();

        expect(both.pendingUndo, isNull);
      },
    );

    test('an archive during a fan-out keeps its own undo', () async {
      northGraph.emails = [email('n3', subject: 'North', received: at)];
      await north.refresh();
      final gate = Completer<void>();
      northGraph.gates['batchMarkRead'] = gate;
      final running = both.markAllWithSubjectRead('North');
      await pumpEventQueue();
      await both.archiveEmail(
        both.summary!.emails.firstWhere((e) => e.id == 't1'),
      );
      gate.complete();
      await running;

      expect(tail.pendingUndo?.summary, 'Archived "Subject"');
      expect(both.pendingUndo?.summary, 'Marked 1 read');
    });

    test('a fan-out finishing after dispose offers no combined undo', () async {
      final gate = Completer<void>();
      northGraph.gates['batchMarkRead'] = gate;
      final running = both.markAllVisibleRead();
      await pumpEventQueue();
      both.dispose();
      gate.complete();
      await running;

      expect(both.pendingUndo?.count, isNot(4));
    });

    test(
      'mark unread where one account has nothing offers only the undo',
      () async {
        northGraph.readChatsToday = ['north-chat'];

        await both.markTodayChatsUnread();

        expect(both.pendingUndo?.summary, 'Marked 1 chat unread');
        expect(both.transientMessage, isNull);
      },
    );

    test('mark unread where no account has anything says so once', () async {
      await both.markTodayChatsUnread();

      expect(
        both.transientMessage,
        const TransientMessage(
          'No chats read today to mark unread.',
          TransientKind.info,
        ),
      );
      expect(north.transientMessage, isNull);
      expect(tail.transientMessage, isNull);
      expect(both.pendingUndo, isNull);
    });

    test(
      "archive in one account shows that account's undo in the merged view",
      () async {
        await both.archiveEmail(
          both.summary!.emails.firstWhere((e) => e.id == 't1'),
        );

        expect(both.pendingUndo?.summary, 'Archived "Subject"');

        await both.performUndo();

        expect(tailGraph.trace, [
          'moveMessage(t1, archive)',
          'moveMessage(t1-moved, inbox)',
        ]);
        expect(northGraph.calls, isEmpty);
        expect(both.pendingUndo, isNull);
      },
    );

    test('search merges both accounts newest first', () async {
      northGraph.recent = [
        email('n-old', subject: 'Budget', received: at.subtract(_hours(5))),
      ];
      tailGraph.recent = [
        email('t-new', subject: 'Budget', received: at),
        email('t-mid', subject: 'Budget', received: at.subtract(_hours(2))),
      ];

      final found = await both.searchEmails('Budget');

      expect(found.map((e) => e.id), ['t-new', 't-mid', 'n-old']);
    });

    test('show older pages both accounts by one cursor', () async {
      DateTime minutesAgo(num minutes) =>
          at.subtract(Duration(seconds: (minutes * 60).round()));
      northGraph.recent = [
        for (var i = 0; i < 60; i++) email('n$i', received: minutesAgo(i)),
      ];
      tailGraph.recent = [
        email('t-a', received: minutesAgo(10.5)),
        email('t-b', received: minutesAgo(30.5)),
        email('t-c', received: minutesAgo(70)),
      ];

      final first = await both.recentInbox();
      final cursor = first.last.received;
      final second = await both.recentInbox(before: cursor);

      expect(first, hasLength(52));
      expect(first.map((e) => e.id), containsAll(['t-a', 't-b', 'n49']));
      expect(first.map((e) => e.id), isNot(contains('t-c')));
      expect(cursor, minutesAgo(49));
      expect(second.map((e) => e.id), [
        for (var i = 50; i < 60; i++) 'n$i',
        't-c',
      ]);
      expect(northGraph.trace.last, 'recentInbox($cursor)');
      expect(tailGraph.trace.last, 'recentInbox($cursor)');
    });

    test('older chats page each account by its own link', () async {
      final northNext = Uri.parse('https://graph.example/north/2');
      northGraph.chatPages = {
        null: (chats: [chat('n-recent', sent: at)], nextLink: northNext),
        northNext: (
          chats: [chat('n-older', sent: at.subtract(_hours(9)))],
          nextLink: null,
        ),
      };
      tailGraph.chatPages = {
        null: (
          chats: [chat('t-recent', sent: at.subtract(_hours(1)))],
          nextLink: null,
        ),
      };

      final first = await both.recentChats();
      expect(first.chats.map((c) => c.chatId), ['n-recent', 't-recent']);
      expect(first.nextLink, isNotNull);

      final second = await both.recentChats(after: first.nextLink);
      expect(second.chats.map((c) => c.chatId), ['n-older']);
      expect(second.nextLink, isNull);
      expect(northGraph.trace.last, 'recentChatsPage($northNext)');
      expect(tailGraph.calls, ['recentChatsPage']);
    });

    test('a browsed, found or listed item belongs to its account', () async {
      final browsed = email(
        't-browsed',
        fromAddress: 'pat@tail.example',
        received: at,
        isRead: true,
      );
      tailGraph
        ..recent = [browsed]
        ..chatPages = {
          null: (chats: [chat('t-listed', sent: at)], nextLink: null),
        };
      await tail.starSender(displayName: 'Pat', address: 'pat@tail.example');

      await both.recentInbox();
      await both.recentChats();
      north.showTransientMessage(
        'A change rebuilds the index',
        TransientKind.info,
      );

      expect(both.accountIdOfEmail('t-browsed'), 'tail');
      expect(both.isStarred(browsed), isTrue);
      await both.setEmailReadFromBrowse(
        't-browsed',
        isRead: false,
        wasUnread: false,
      );
      await both.setChatReadFromBrowse(
        chat('t-listed', sent: at),
        isRead: true,
      );
      expect(
        tailGraph.trace,
        containsAll(['markEmailUnread(t-browsed)', 'markChatRead(t-listed)']),
      );
      expect(
        northGraph.calls,
        isNot(anyOf(contains('markEmailUnread'), contains('markChatRead'))),
      );
    });

    test('a reminded email read off every list belongs to the account '
        'holding the reminder', () async {
      final reminded = tail.summary!.emails.firstWhere((e) => e.id == 't1');
      await tail.remind(reminded, at.add(const Duration(hours: 1)));
      await tail.markRead('t1');
      final fresh = MergedWorkday([
        (accountId: 'north', inbox: north),
        (accountId: 'tail', inbox: tail),
      ]);
      addTearDown(fresh.dispose);

      expect(fresh.accountIdOfEmail('t1'), 'tail');
      await fresh.markUnread(reminded);
      expect(tailGraph.trace, contains('markEmailUnread(t1)'));
      expect(northGraph.calls, isNot(contains('markEmailUnread')));
    });

    test("unstarring an email's sender unstars it in that email's account "
        'only', () async {
      tailGraph.emails = [
        email('t-pat', fromAddress: 'pat@x.example', received: at),
      ];
      await tail.refresh();
      for (final inbox in [north, tail]) {
        await inbox.starSender(displayName: 'Pat', address: 'pat@x.example');
      }

      await both.unstarSenderOf(
        both.summary!.emails.firstWhere((e) => e.id == 't-pat'),
      );

      expect(tail.starredSenders, isEmpty);
      expect(north.starredSenders.map((s) => s.address), ['pat@x.example']);
    });

    test('older chats page on in a rebuilt workday', () async {
      final northNext = Uri.parse('https://graph.example/north/2');
      northGraph.chatPages = {
        null: (chats: [chat('n-recent', sent: at)], nextLink: northNext),
        northNext: (
          chats: [chat('n-older', sent: at.subtract(_hours(9)))],
          nextLink: null,
        ),
      };
      tailGraph.chatPages = {
        null: (chats: [chat('t-recent', sent: at)], nextLink: null),
      };
      final first = await both.recentChats();

      final rebuilt = MergedWorkday([
        (accountId: 'tail', inbox: tail),
        (accountId: 'north', inbox: north),
      ], memory: both.memory);
      addTearDown(rebuilt.dispose);
      final second = await rebuilt.recentChats(after: first.nextLink);

      expect(second.chats.map((c) => c.chatId), ['n-older']);
      expect(northGraph.trace.last, 'recentChatsPage($northNext)');
      expect(tailGraph.calls, ['recentChatsPage']);
    });

    test(
      'a page link handed out by the rebuilt workday is a new one',
      () async {
        final northNext = Uri.parse('https://graph.example/north/2');
        northGraph.chatPages = {
          null: (chats: [chat('n-recent', sent: at)], nextLink: northNext),
        };
        final first = await both.recentChats();
        final rebuilt = MergedWorkday([
          (accountId: 'north', inbox: north),
          (accountId: 'tail', inbox: tail),
        ], memory: both.memory);
        addTearDown(rebuilt.dispose);

        final again = await rebuilt.recentChats();

        expect(again.nextLink, isNot(first.nextLink));
      },
    );

    test('an item live in one account belongs to it before any list', () async {
      tailGraph.recent = [email('n1', received: at)];
      await both.recentInbox();

      expect(both.accountIdOfEmail('n1'), 'north');
    });

    test(
      'starring from Settings reaches every account; unstarring each holder',
      () async {
        await both.starSender(displayName: 'Pat', address: 'pat@x.example');
        expect(north.starredSenders.map((s) => s.address), ['pat@x.example']);
        expect(tail.starredSenders.map((s) => s.address), ['pat@x.example']);

        await tail.starSender(displayName: 'Lee', address: 'lee@x.example');
        await both.unstar('lee@x.example');
        await both.unstar('PAT@x.example');

        expect(both.starredSenders, isEmpty);
      },
    );

    test('the agenda and working hours load in every account; a failure is '
        'reported after both finish', () async {
      tailGraph.failures['eventsInRange'] = Exception('offline');

      await expectLater(both.refreshAgenda(), throwsException);
      expect(northGraph.calls, contains('eventsInRange'));

      await both.loadWorkingHours();
      expect(northGraph.calls, contains('workingHours'));
      expect(tailGraph.calls, contains('workingHours'));
    });
  });
}

Duration _hours(int hours) => Duration(hours: hours);
