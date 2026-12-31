// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart';
import 'package:timezone/timezone.dart' as tz;

import 'support.dart';

void main() {
  late tz.Location chicago;
  late DateTime now;
  late FakeGraph graph;
  late FakeNotifier notifier;
  late FakeDelay delay;
  late MemoryKeyValueStore store;
  late bool focused;
  late bool present;

  setUpAll(() {
    initializeTimeZones();
    chicago = tz.getLocation('America/Chicago');
  });

  setUp(() {
    now = tz.TZDateTime(chicago, 2026, 11, 26, 10);
    graph = FakeGraph()..clock = () => now;
    notifier = FakeNotifier();
    delay = FakeDelay();
    store = MemoryKeyValueStore();
    focused = false;
    present = true;
  });

  DateTime at(int hour, [int minute = 0]) =>
      tz.TZDateTime(chicago, 2026, 11, 26, hour, minute);

  Inbox makeInbox() => Inbox(
    graph: graph,
    notifier: notifier,
    store: store,
    now: () => now,
    delay: delay.call,
    isWindowFocused: () => focused,
    isUserPresent: () => present,
  );

  List<String> ids(Inbox inbox) => [
    for (final e in inbox.summary!.emails) e.id,
  ];

  group('workday', () {
    test('Inbox is a Workday', () async {
      graph.emails = [email('e1', received: at(9))];
      final Workday workday = makeInbox();
      expect(workday.summary, isNull);
      await (workday as Inbox).refresh();
      expect(workday.summary!.emails.single.id, 'e1');
    });

    test(
      'isExternalSender compares the sender domain with the mailbox domain',
      () async {
        final inbox = makeInbox();
        final outsider = email(
          'e1',
          fromAddress: 'a@fabrikam.example',
          received: at(9),
        );
        expect(inbox.isExternalSender(outsider), isFalse);
        await inbox.refresh();
        expect(inbox.isExternalSender(outsider), isTrue);
        expect(
          inbox.isExternalSender(
            email('e2', fromAddress: 'b@Contoso.example', received: at(9)),
          ),
          isFalse,
        );
        expect(
          inbox.isExternalSender(
            email('e3', fromAddress: 'no-at-sign', received: at(9)),
          ),
          isFalse,
        );
      },
    );

    test('an Inbox owns no account ids', () async {
      final Workday workday = makeInbox();
      final sender = email('e1', received: at(9));
      expect(workday.accountIdOfEmail(sender.id), isNull);
      expect(workday.accountIdOfMeeting('m1'), isNull);
      expect(
        workday.accountIdOfChat(
          ChatMessage(
            id: 'chat-message-1',
            chatId: 'c1',
            topic: '',
            from: 'Sender',
            preview: '',
            sent: at(9),
            otherParticipants: const [],
            webUrl: null,
            isRead: false,
          ),
        ),
        isNull,
      );
    });

    test('mailFoldersFor ignores the email and lists the folders', () async {
      final Workday workday = makeInbox();
      graph.mailFolders = [
        const MailFolder(id: 'f1', displayName: 'Projects', depth: 0),
      ];
      final folders = await workday.mailFoldersFor(
        email('e1', received: at(9)),
      );
      expect(folders.single.id, 'f1');
    });
  });

  group('refresh', () {
    test('fills meetings, chats and emails and clears the failure', () async {
      graph
        ..next = meeting('m1', start: at(11), end: at(12))
        ..later = [meeting('m2', start: at(14), end: at(15))]
        ..emails = [email('e1', received: at(9)), email('e2', received: at(8))]
        ..totalCount = 7
        ..chats = [chat('c1', sent: at(9, 30))]
        ..presence = Presence.busy
        ..statusMessage = 'Writing';
      final inbox = makeInbox();
      var notified = 0;
      inbox.addListener(() => notified++);

      await inbox.refresh();

      expect(inbox.nextMeeting?.id, 'm1');
      expect([for (final m in inbox.laterToday) m.id], ['m2']);
      expect(ids(inbox), ['e1', 'e2']);
      expect(inbox.unreadEmailCount, 7);
      expect(inbox.unreadChatCount, 1);
      expect(inbox.currentPresence, Presence.busy);
      expect(inbox.customStatusMessage, 'Writing');
      expect(inbox.lastRefreshFailed, isFalse);
      expect(inbox.remainingMeetingCount, 2);
      expect(notified, greaterThan(0));
    });

    test('a Graph error sets lastRefreshFailed and the next success '
        'clears it', () async {
      graph.emails = [email('e1', received: at(9))];
      graph.failures['todaysMeetings'] = GraphError(
        status: 500,
        method: 'GET',
        path: '/me/calendarView',
      );
      final inbox = makeInbox();

      await inbox.refresh();
      expect(inbox.lastRefreshFailed, isTrue);
      expect(ids(inbox), ['e1']);

      graph.failures.clear();
      await inbox.refresh();
      expect(inbox.lastRefreshFailed, isFalse);
    });

    test('SignInRequired from the token callback propagates', () async {
      Future<String> token() async => throw const SignInRequired();
      final api = GraphApi(
        GraphHttp(
          token,
          client: MockClient((_) async => http.Response('{}', 200)),
          sleep: (_) async {},
        ),
        clientId: 'client',
        token: token,
        sleep: (_) async {},
      );
      final inbox = Inbox(
        graph: api,
        notifier: notifier,
        store: store,
        now: () => now,
        delay: delay.call,
      );

      await expectLater(inbox.refresh(), throwsA(isA<SignInRequired>()));
      expect(inbox.lastRefreshFailed, isFalse);
    });

    test('SignInRequired from one of the parallel reads propagates', () async {
      graph.failures['unreadEmails'] = const SignInRequired();
      final inbox = makeInbox();

      await expectLater(inbox.refresh(), throwsA(isA<SignInRequired>()));
    });

    test('refreshIfStale skips a refresh within 30 seconds', () async {
      final inbox = makeInbox();
      await inbox.refresh();
      final before = graph.calls.where((c) => c == 'unreadEmails').length;

      now = now.add(const Duration(seconds: 10));
      await inbox.refreshIfStale();
      expect(graph.calls.where((c) => c == 'unreadEmails').length, before);

      now = now.add(const Duration(seconds: 30));
      await inbox.refreshIfStale();
      expect(graph.calls.where((c) => c == 'unreadEmails').length, before + 1);
    });

    test('concurrent refreshes share one', () async {
      final gate = graph.gates['unreadEmails'] = Completer<void>();
      final inbox = makeInbox();

      final first = inbox.refresh();
      final second = inbox.refresh();
      final stale = inbox.refreshIfStale();
      gate.complete();
      await Future.wait([first, second, stale]);

      expect(graph.calls.where((c) => c == 'unreadEmails').length, 1);
      await inbox.refresh();
      expect(graph.calls.where((c) => c == 'unreadEmails').length, 2);
    });

    test('a refresh in flight at reset schedules nothing', () async {
      graph
        ..later = [meeting('m1', start: at(11), end: at(12))]
        ..emails = [email('e1', received: at(9))];
      final inbox = makeInbox();
      await inbox.applyPreferences(
        const InboxPreferences(
          meetingReminders: true,
          newEmailNudge: NudgeScope.everyone,
        ),
      );
      final gate = graph.gates['unreadEmails'] = Completer<void>();

      final refresh = inbox.refresh();
      await pumpEventQueue();
      await inbox.reset();
      gate.complete();
      await refresh;

      expect(notifier.meetingReminders, isNull);
      expect(notifier.shown, isEmpty);
    });

    test('showing all emails is persisted and lifts the cap', () async {
      final inbox = makeInbox();
      await inbox.refresh();
      await inbox.setShowingAllEmails(true);

      expect(graph.trace.last, 'unreadEmails(999)');
      expect(makeInbox().showingAllEmails, isTrue);
    });
  });

  group('mail', () {
    test('optimistic mark-read reverts in place on failure', () async {
      graph.emails = [
        email('e1', received: at(9)),
        email('e2', received: at(8)),
        email('e3', received: at(7)),
      ];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.gates['markEmailRead'] = Completer<void>();
      graph.failures['markEmailRead'] = GraphError(
        status: 500,
        method: 'PATCH',
        path: '/me/messages/e2',
      );

      final pending = inbox.markRead('e2');
      await pumpEventQueue();
      expect(ids(inbox), ['e1', 'e3']);
      expect(inbox.unreadEmailCount, 2);

      graph.gates['markEmailRead']!.complete();
      await pending;
      expect(ids(inbox), ['e1', 'e2', 'e3']);
      expect(inbox.unreadEmailCount, 3);
    });

    test('a mark-read that hits SignInRequired reverts and rethrows', () async {
      graph.emails = [email('e1', received: at(9))];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.failures['markEmailRead'] = const SignInRequired();

      await expectLater(inbox.markRead('e1'), throwsA(isA<SignInRequired>()));
      expect(ids(inbox), ['e1']);
    });

    test('bulk mark-read reverts only the failed ids and offers undo for '
        '8 s', () async {
      graph.emails = [
        email('e1', received: at(9)),
        email('e2', received: at(8)),
        email('e3', received: at(7)),
      ];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.batchFailures = {'e2'};
      // A refetch would show nothing, so e2 can only come back by revert.
      graph.emails = [];

      await inbox.markAllVisibleRead();

      expect(graph.trace, contains('batchMarkRead([e1, e2, e3])'));

      expect(ids(inbox), ['e2']);
      expect(inbox.unreadEmailCount, 1);
      expect(inbox.pendingUndo?.summary, 'Marked 3 read');
      expect(delay.pending.single.$1, const Duration(seconds: 8));

      await delay.release(const Duration(seconds: 8));
      expect(inbox.pendingUndo, isNull);
    });

    test(
      'a refresh during a bulk mark-read leaves no duplicate rows',
      () async {
        graph.emails = [
          email('e1', received: at(9)),
          email('e2', received: at(8)),
        ];
        final inbox = makeInbox();
        await inbox.refresh();
        graph
          ..batchFailures = {'e2'}
          ..gates['batchMarkRead'] = Completer<void>();

        final pending = inbox.markAllVisibleRead();
        await pumpEventQueue();
        await inbox.refresh();
        graph.gates['batchMarkRead']!.complete();
        await pending;

        expect(ids(inbox), ['e1', 'e2']);
      },
    );

    test('undo of a bulk mark-read marks the same ids unread', () async {
      graph.emails = [
        email('e1', received: at(9)),
        email('e2', received: at(8)),
      ];
      final inbox = makeInbox();
      await inbox.refresh();
      await inbox.markAllVisibleRead();

      await inbox.performUndo();

      expect(graph.log.where((c) => c.$1 == 'batchMarkUnread').single.$2, [
        ['e1', 'e2'],
      ]);
      expect(inbox.pendingUndo, isNull);
      expect(ids(inbox), ['e1', 'e2']);
    });

    test('a later undo replaces the earlier one and its timer', () async {
      graph.emails = [
        email('e1', received: at(9), inferenceClassification: 'other'),
        email('e2', received: at(8)),
      ];
      final inbox = makeInbox();
      await inbox.refresh();
      await inbox.markOtherInboxRead();
      await inbox.setFlaggedAllVisible(flagged: true);

      await delay.release(const Duration(seconds: 8));
      expect(inbox.pendingUndo, isNull);
      expect(inbox.summary!.emails.single.isFlagged, isTrue);
    });

    test('undo after a move uses the id the move returned', () async {
      final original = email('e1', subject: 'Quarterly plan', received: at(9));
      graph.emails = [original];
      graph.moveResults['e1'] = 'archived-1';
      graph.moveResults['archived-1'] = 'restored-1';
      final inbox = makeInbox();
      await inbox.refresh();

      await inbox.archiveEmail(original);
      expect(inbox.summary!.emails, isEmpty);
      expect(inbox.unreadEmailCount, 0);
      expect(inbox.pendingUndo?.summary, 'Archived "Quarterly plan"');

      await inbox.performUndo();
      expect(graph.log.where((c) => c.$1 == 'moveMessage').map((c) => c.$2), [
        ['e1', 'archive'],
        ['archived-1', 'inbox'],
      ]);
      expect(ids(inbox), ['restored-1']);
      expect(inbox.unreadEmailCount, 1);
    });

    test('a message the app shows lasts the banner lifetime', () async {
      final inbox = makeInbox();

      inbox.showTransientMessage("Couldn't do that.", TransientKind.error);

      expect(
        inbox.transientMessage,
        const TransientMessage("Couldn't do that.", TransientKind.error),
      );
      await delay.release(Inbox.transientLifetime);
      expect(inbox.transientMessage, isNull);
    });

    test('a refused move puts the row back with an error note', () async {
      final original = email('e1', received: at(9));
      graph.emails = [original];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.failures['moveMessage'] = GraphError(
        status: 404,
        method: 'POST',
        path: '/me/messages/e1/move',
      );

      await inbox.deleteEmail(original);

      expect(ids(inbox), ['e1']);
      expect(
        inbox.transientMessage,
        const TransientMessage(
          "Couldn't delete that message.",
          TransientKind.error,
        ),
      );
      expect(inbox.pendingUndo, isNull);
    });

    test(
      'a message deleted while its mark-read is pending stays gone',
      () async {
        final original = email('e1', received: at(9));
        graph.emails = [original];
        graph.moveResults['e1'] = 'deleted-1';
        final inbox = makeInbox();
        await inbox.refresh();
        final gate = graph.gates['markEmailRead'] = Completer<void>();
        graph.failures['markEmailRead'] = GraphError(
          status: 404,
          method: 'PATCH',
          path: '/me/messages/e1',
          code: 'ErrorItemNotFound',
        );

        final marking = inbox.markRead('e1').catchError((Object _) {});
        await inbox.deleteEmail(original);
        gate.complete();
        await marking;

        expect(ids(inbox), isEmpty);
        expect(inbox.unreadEmailCount, 0);
      },
    );

    test('a reminder follows its message through a move', () async {
      final original = email('e1', received: at(9));
      graph.emails = [original];
      graph.moveResults['e1'] = 'moved-1';
      final inbox = makeInbox();
      await inbox.refresh();
      await inbox.remind(original, at(16));
      expect(notifier.scheduled.keys, ['blick.reminder.e1']);

      await inbox.archiveEmail(original);

      expect(inbox.reminders, {'moved-1': at(16)});
      expect(notifier.scheduled.keys, ['blick.reminder.moved-1']);
      expect(makeInbox().reminders, {
        'moved-1': DateTime.fromMillisecondsSinceEpoch(
          at(16).millisecondsSinceEpoch,
          isUtc: true,
        ),
      });
    });
  });

  group('recipient suggestions', () {
    const ann = AddressBookEntry(name: 'Ann', address: 'ann@contoso.example');
    const bo = AddressBookEntry(name: 'Bo', address: 'bo@contoso.example');
    const cy = AddressBookEntry(name: 'Cy', address: 'cy@contoso.example');
    const me = AddressBookEntry(name: 'Me', address: 'me@contoso.example');

    List<String> names(Inbox inbox) => [
      for (final entry in inbox.recipientSuggestions()) entry.name,
    ];

    test('puts the people the user writes to and chats with first', () async {
      graph
        ..emails = [email('e1', received: at(9), from: 'Newsletter')]
        ..sent = [ann, bo]
        ..partners = [me, cy, bo];
      final inbox = makeInbox();
      await inbox.refresh();
      expect(names(inbox), ['Newsletter']);

      var changes = 0;
      inbox.addListener(() => changes++);
      await inbox.loadContacts();
      expect(names(inbox), ['Bo', 'Ann', 'Cy', 'Newsletter']);
      expect(changes, 1);
    });

    test('reads them again only once they are old', () async {
      graph.sent = [ann];
      final inbox = makeInbox();
      await inbox.loadContacts();
      await inbox.loadContacts();
      expect(graph.calls.where((c) => c == 'sentRecipients'), hasLength(1));
      now = now.add(Inbox.contactsLifetime);
      await inbox.loadContacts();
      expect(graph.calls.where((c) => c == 'sentRecipients'), hasLength(2));
    });

    test('keeps the half that worked and tries again next time', () async {
      graph
        ..sent = [ann]
        ..failures['chatPartners'] = GraphError(
          status: 403,
          method: 'GET',
          path: '/me/chats',
        );
      final inbox = makeInbox();
      await inbox.loadContacts();
      expect(names(inbox), ['Ann']);
      graph
        ..failures.clear()
        ..partners = [cy];
      await inbox.loadContacts();
      expect(names(inbox), ['Ann', 'Cy']);
    });

    test('asks for sign-in when the session ended', () async {
      graph.failures['sentRecipients'] = const SignInRequired();
      await expectLater(
        makeInbox().loadContacts(),
        throwsA(isA<SignInRequired>()),
      );
    });

    test('forgets them on reset', () async {
      graph.sent = [ann];
      final inbox = makeInbox();
      await inbox.loadContacts();
      await inbox.reset();
      expect(names(inbox), isEmpty);
    });
  });

  group('meetings', () {
    test('RSVP marks the matching invite emails read', () async {
      graph
        ..next = meeting(
          'm1',
          subject: 'Design Review',
          start: at(11),
          end: at(12),
          response: MeetingResponse.notResponded,
        )
        ..emails = [
          email(
            'invite',
            subject: 'Design Review',
            received: at(8),
            meetingMessageType: 'meetingRequest',
            meetingStart: at(11),
            meetingEnd: at(12),
          ),
          email('other', subject: 'Lunch', received: at(7)),
        ];
      final inbox = makeInbox();
      await inbox.refresh();

      await inbox.respondToMeeting(MeetingResponse.accepted);

      expect(inbox.nextMeeting?.responseStatus, MeetingResponse.accepted);
      expect(graph.trace, contains('markEmailRead(invite)'));
      expect(ids(inbox), ['other']);
    });

    test('a refused RSVP reverts the response', () async {
      graph.next = meeting(
        'm1',
        start: at(11),
        end: at(12),
        response: MeetingResponse.notResponded,
      );
      final inbox = makeInbox();
      await inbox.refresh();
      graph.failures['respondToMeeting'] = GraphError(
        status: 400,
        method: 'POST',
        path: '/me/events/m1/accept',
      );

      await inbox.respondToMeeting(MeetingResponse.accepted, meetingId: 'm1');

      expect(inbox.nextMeeting?.responseStatus, MeetingResponse.notResponded);
    });

    test('overlapping meetings conflict until one is declined', () async {
      graph
        ..next = meeting('m1', start: at(11), end: at(12))
        ..later = [
          meeting('m2', start: at(11, 30), end: at(12, 30)),
          meeting('m3', start: at(13), end: at(14)),
        ];
      final inbox = makeInbox();
      await inbox.refresh();

      Map<String, bool> conflicts() => {
        for (final m in inbox.allKnownMeetings) m.id: m.hasConflict,
      };
      expect(conflicts(), {'m1': true, 'm2': true, 'm3': false});

      await inbox.respondToMeeting(MeetingResponse.declined, meetingId: 'm2');
      expect(conflicts(), {'m1': false, 'm2': false, 'm3': false});
    });

    test('an invite conflicts with a calendar event outside today', () async {
      final tomorrow = at(10).add(const Duration(days: 1));
      final end = tomorrow.add(const Duration(hours: 1));
      graph
        ..emails = [
          email(
            'invite',
            subject: 'Board',
            received: at(8),
            meetingMessageType: 'meetingRequest',
            meetingStart: tomorrow,
            meetingEnd: end,
          ),
        ]
        ..calendar = [
          meeting('board', subject: 'Board', start: tomorrow, end: end),
          meeting(
            'dentist',
            start: tomorrow.add(const Duration(minutes: 30)),
            end: end,
          ),
        ];
      final inbox = makeInbox();
      await inbox.refresh();

      final invite = inbox.meetingMatching(inbox.summary!.emails.single);
      expect(invite?.id, 'board');
      expect(invite?.hasConflict, isTrue);
      expect(inbox.inviteMeetings.keys, ['invite']);
    });

    test('a refused delete puts the meeting back', () async {
      graph
        ..next = meeting('m1', start: at(11), end: at(12))
        ..later = [meeting('m2', start: at(13), end: at(14))];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.gates['deleteEvent'] = Completer<void>();
      graph.failures['deleteEvent'] = GraphError(
        status: 403,
        method: 'DELETE',
        path: '/me/events/m1',
      );

      final pending = inbox.deleteMeeting('m1');
      await pumpEventQueue();
      expect(inbox.nextMeeting?.id, 'm2');

      graph.gates['deleteEvent']!.complete();
      await pending;
      expect(inbox.nextMeeting?.id, 'm1');
    });

    test('the current meeting moves on as one ends', () async {
      graph
        ..next = meeting('m1', start: at(9, 30), end: at(10, 30))
        ..later = [
          meeting('m2', start: at(10, 30), end: at(11)),
          meeting('m3', start: at(13), end: at(14)),
        ];
      final inbox = makeInbox();
      await inbox.refresh();

      expect(inbox.currentMeeting(at(10, 29))?.id, 'm1');
      expect(inbox.currentMeeting(at(10, 30))?.id, 'm2');
      expect(
        [for (final m in inbox.remainingLaterToday(at(10, 30))) m.id],
        ['m3'],
      );
    });
  });

  group('presence', () {
    WorkingHours nineToFive() => WorkingHours(
      weekdays: const {2, 3, 4, 5, 6},
      startMinute: 9 * 60,
      endMinute: 17 * 60,
      timeZone: chicago,
    );

    test('pins Offline outside working hours and releases the automatic '
        'pin inside them', () async {
      graph.hours = nineToFive();
      now = at(18);
      final inbox = makeInbox();
      await inbox.applyPreferences(
        const InboxPreferences(offlineOutsideWorkingHours: true),
      );

      await inbox.refresh();
      expect(graph.trace, contains('applyPreferredPresence(Presence.offline)'));
      expect(inbox.currentPresence, Presence.offline);

      now = at(18).add(const Duration(hours: 15));
      await inbox.refresh();
      expect(graph.log.where((c) => c.$1 == 'applyPreferredPresence').last.$2, [
        Presence.unknown,
      ]);
      expect(inbox.currentPresence, Presence.available);
    });

    test('a pin the user chose is left alone', () async {
      graph.hours = nineToFive();
      final inbox = makeInbox();
      await inbox.applyPreferences(
        const InboxPreferences(offlineOutsideWorkingHours: true),
      );
      await inbox.setPresence(Presence.busy);
      now = at(20);

      await inbox.refresh();

      expect(
        graph.log.where((c) => c.$1 == 'applyPreferredPresence').length,
        1,
      );
    });

    test('nothing changes inside working hours with the setting off', () async {
      graph.hours = nineToFive();
      now = at(22);
      final inbox = makeInbox();

      await inbox.refresh();

      expect(graph.calls, isNot(contains('applyPreferredPresence')));
      expect(graph.calls, isNot(contains('workingHours')));
    });

    test(
      'the presence session is renewed only while the user is present',
      () async {
        final inbox = makeInbox();
        await inbox.refresh();
        expect(graph.calls, contains('refreshPresenceSession'));

        graph.calls.clear();
        present = false;
        await inbox.refresh();
        expect(graph.calls, isNot(contains('refreshPresenceSession')));

        await inbox.setPresence(Presence.busy);
        expect(graph.trace, contains('applyPreferredPresence(Presence.busy)'));
      },
    );

    test('ending the presence session is best effort', () async {
      final inbox = makeInbox();
      await inbox.endPresenceSession();
      expect(graph.calls, contains('clearSessionPresence'));

      graph.failures['clearSessionPresence'] = const SignInRequired();
      await inbox.endPresenceSession();
    });

    test('picking a status turns Out of Office off first', () async {
      graph.outOfOffice = true;
      final inbox = makeInbox();
      await inbox.refresh();

      expect(await inbox.setPresence(Presence.available), isTrue);
      expect(inbox.isOutOfOffice, isFalse);
      expect(
        graph.calls.indexOf('disableAutomaticReplies'),
        lessThan(graph.calls.indexOf('applyPreferredPresence')),
      );
    });

    test('a refused status message reverts with a note', () async {
      final inbox = makeInbox();
      await inbox.refresh();
      graph.failures['setStatusMessage'] = GraphError(
        status: 500,
        method: 'POST',
        path: '/me/presence/setStatusMessage',
      );

      await inbox.setCustomStatusMessage('  Out for lunch ');

      expect(inbox.customStatusMessage, '');
      expect(inbox.transientMessage?.kind, TransientKind.error);
    });

    test('a failed status message returns false', () async {
      final inbox = makeInbox();
      await inbox.refresh();

      expect(await inbox.setCustomStatusMessage('Out for lunch'), isTrue);

      graph.failures['setStatusMessage'] = GraphError(
        status: 500,
        method: 'POST',
        path: '/me/presence/setStatusMessage',
      );
      expect(await inbox.setCustomStatusMessage('Back soon'), isFalse);
      expect(inbox.customStatusMessage, 'Out for lunch');
    });
  });

  group('notifications', () {
    test('a new message nudges when the window is not focused', () async {
      graph.emails = [email('e1', received: at(9))];
      final inbox = makeInbox();
      await inbox.applyPreferences(
        const InboxPreferences(
          newEmailNudge: NudgeScope.everyone,
          newChatNudge: NudgeScope.everyone,
        ),
      );
      await inbox.refresh();
      expect(notifier.shown, isEmpty);

      graph
        ..emails = [
          email('e2', from: 'Ana', received: at(9, 30)),
          ...graph.emails,
        ]
        ..chats = [chat('c1', sent: at(9, 40))];
      await inbox.refresh();

      final nudges = notifier.shown.single;
      expect(
        [for (final n in nudges) n.id],
        [
          'blick.message.mail.e2',
          'blick.message.chat.c1|${at(9, 40).millisecondsSinceEpoch ~/ 1000}',
        ],
      );
      expect(nudges.first.title, 'Ana');
      expect(nudges.first.payload['emailId'], 'e2');
    });

    test('no nudge while the window is focused, nor later', () async {
      final inbox = makeInbox();
      await inbox.applyPreferences(
        const InboxPreferences(newEmailNudge: NudgeScope.everyone),
      );
      await inbox.refresh();
      focused = true;
      graph.emails = [email('e1', received: at(9))];
      await inbox.refresh();
      focused = false;
      await inbox.refresh();

      expect(notifier.shown, isEmpty);
    });

    test('the starred scope nudges only for starred senders', () async {
      final inbox = makeInbox();
      await inbox.starSender(
        displayName: 'Ana',
        address: 'ana@contoso.example',
      );
      await inbox.refresh();
      graph.emails = [
        email('e1', fromAddress: 'ana@contoso.example', received: at(9)),
        email('e2', fromAddress: 'bo@contoso.example', received: at(8)),
      ];
      await inbox.refresh();

      expect(
        [for (final n in notifier.shown.single) n.id],
        ['blick.message.mail.e1'],
      );
    });

    test('meeting reminders follow the setting', () async {
      graph
        ..next = meeting(
          'm1',
          subject: 'Standup',
          start: at(10, 0).add(const Duration(seconds: 30)),
          end: at(10, 30),
        )
        ..later = [
          meeting(
            'm2',
            subject: 'Review',
            start: at(11),
            end: at(12),
            joinUrl: 'https://teams.microsoft.com/l/meetup-join/x',
          ),
        ];
      final inbox = makeInbox();
      await inbox.refresh();
      expect(notifier.meetingReminders, isNull);

      await inbox.applyPreferences(
        const InboxPreferences(meetingReminders: true),
      );
      final reminder = notifier.meetingReminders!.single;
      expect(reminder.id, 'blick.meeting.m2');
      expect(reminder.title, 'Review');
      expect(reminder.body, 'Starts in 1 minute');
      expect(reminder.fireAt, at(10, 59));
      expect(reminder.expiresAt, at(11));
      expect(reminder.payload['joinUrl'], isNotNull);

      await inbox.applyPreferences(const InboxPreferences());
      expect(notifier.meetingReminders, isNull);
    });

    test('reset cancels everything and forgets the account', () async {
      graph.emails = [email('e1', received: at(9))];
      final inbox = makeInbox();
      await inbox.refresh();
      await inbox.remind(inbox.summary!.emails.single, at(15));
      await inbox.setPresence(Presence.busy);
      await AutomaticPresenceStore(store).setAutomaticExpiry(at(20));

      await inbox.reset();

      expect(inbox.summary, isNull);
      expect(inbox.reminders, isEmpty);
      expect(notifier.cancelAllCount, 1);
      expect(graph.currentUserId, '');
      expect(PreferredPresenceStore(store).current(now: now), isNull);
      expect(AutomaticPresenceStore(store).automaticExpiry, isNull);
    });

    test('a failing notifier never escapes refresh nor stops it', () async {
      graph
        ..next = meeting('m1', start: at(11), end: at(12))
        ..emails = [email('e1', received: at(9))];
      final failing = FailingNotifier();
      final inbox = Inbox(
        graph: graph,
        notifier: failing,
        store: store,
        now: () => now,
        delay: delay.call,
      );
      await inbox.applyPreferences(
        const InboxPreferences(
          meetingReminders: true,
          newEmailNudge: NudgeScope.everyone,
        ),
      );
      await inbox.refresh();
      graph.emails = [email('e2', received: at(9, 30)), ...graph.emails];
      final before = failing.calls;

      await inbox.refresh();

      expect(inbox.lastRefreshFailed, isFalse);
      expect(ids(inbox), ['e2', 'e1']);
      expect(failing.calls - before, greaterThanOrEqualTo(2));

      await inbox.remind(inbox.summary!.emails.first, at(15));
      expect(inbox.reminders, isEmpty);
      expect(inbox.transientMessage?.text, "Couldn't set a reminder.");
      await inbox.reset();
    });
  });

  group('chats', () {
    test('a refused mark-read puts the chat back in order', () async {
      graph.chats = [chat('c1', sent: at(9, 30)), chat('c2', sent: at(9))];
      final inbox = makeInbox();
      await inbox.refresh();
      graph.failures['markChatRead'] = GraphError(
        status: 500,
        method: 'POST',
        path: '/chats/c1/markChatReadForUser',
      );

      await inbox.markChatRead(inbox.summary!.chats.first);

      expect([for (final c in inbox.summary!.chats) c.chatId], ['c1', 'c2']);
    });

    test("marking today's chats unread offers an undo", () async {
      final inbox = makeInbox();
      await inbox.refresh();
      graph
        ..readChatsToday = ['c1']
        ..chats = [chat('c1', sent: at(9))];

      await inbox.markTodayChatsUnread();

      expect(graph.trace, contains('markChatUnread(c1)'));
      expect([for (final c in inbox.summary!.chats) c.chatId], ['c1']);
      expect(inbox.activeBulkActivity, isNull);
      expect(inbox.pendingUndo?.summary, 'Marked 1 chat unread');

      await inbox.performUndo();
      expect(graph.trace, contains('markChatRead(c1)'));
    });

    test("nothing to mark unread says so", () async {
      final inbox = makeInbox();
      await inbox.refresh();

      await inbox.markTodayChatsUnread();

      expect(
        inbox.transientMessage,
        const TransientMessage(
          'No chats read today to mark unread.',
          TransientKind.info,
        ),
      );
      expect(inbox.pendingUndo, isNull);
    });

    test('nothing to mark unread is handed to onNothing instead', () async {
      final inbox = makeInbox();
      await inbox.refresh();
      final notes = <String>[];

      await inbox.markTodayChatsUnread(onNothing: notes.add);

      expect(notes, ['No chats read today to mark unread.']);
      expect(inbox.transientMessage, isNull);
    });
  });
}
