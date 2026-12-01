// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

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
    expect(notified, before);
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
}
