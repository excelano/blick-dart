// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart';
import 'package:timezone/timezone.dart' as tz;

import 'support.dart';

void main() {
  late DateTime now;
  late DemoGraphApi demo;
  late Inbox inbox;

  setUpAll(initializeTimeZones);

  setUp(() async {
    now = tz.TZDateTime(tz.getLocation('America/Chicago'), 2026, 11, 26, 9);
    demo = DemoGraphApi(now: () => now);
    inbox = Inbox(
      graph: demo,
      notifier: FakeNotifier(),
      store: MemoryKeyValueStore(),
      now: () => now,
      delay: FakeDelay().call,
    );
    await inbox.refresh();
  });

  test('every surface of the inbox has something', () async {
    expect(inbox.lastRefreshFailed, isFalse);
    expect(
      inbox.nextMeeting?.joinUrl,
      startsWith('https://teams.microsoft.com/'),
    );
    expect(inbox.laterToday, hasLength(3));
    expect(inbox.laterToday.where((m) => m.hasConflict), hasLength(2));
    expect(
      inbox.laterToday.where(
        (m) => m.responseStatus == MeetingResponse.notResponded,
      ),
      hasLength(1),
    );
    final emails = inbox.summary!.emails;
    expect(emails, hasLength(9));
    expect(
      emails.where((e) => e.inferenceClassification == 'other'),
      isNotEmpty,
    );
    expect(emails.where((e) => e.isMailingList), hasLength(1));
    expect(emails.where((e) => e.isFlagged), hasLength(1));
    expect(
      emails.where((e) => !e.fromAddress.contains('northwind.example')),
      hasLength(1),
    );
    expect(
      inbox.inviteMeetings.values.single.subject,
      'Quarterly Governance Board',
    );
    expect(inbox.summary!.chats, hasLength(4));
    expect(inbox.currentPresence, Presence.available);
    expect(await demo.workingHours(), isNotNull);

    await inbox.refreshAgenda();
    expect(inbox.agendaMeetings.length, greaterThanOrEqualTo(8));

    final groupChat = inbox.summary!.chats.firstWhere(
      (c) => c.topic == 'Vendor Risk',
    );
    final thread = await inbox.fetchChatThread(groupChat.chatId!);
    expect(thread.messages.length, greaterThan(2));
  });

  test('mutations change what later reads return', () async {
    final first = inbox.summary!.emails.first;
    await inbox.archiveEmail(first);
    await inbox.markChatRead(inbox.summary!.chats.first);
    await inbox.refresh();

    expect(inbox.summary!.emails.map((e) => e.id), isNot(contains(first.id)));
    expect(inbox.summary!.chats, hasLength(3));

    await inbox.performUndo();
    await inbox.refresh();
    expect(
      inbox.summary!.emails.map((e) => e.subject),
      contains(first.subject),
    );
  });

  test('the second demo account has its own domain and workday', () async {
    final second = DemoGraphApi(
      now: () => now,
      domain: 'fabrikam.example',
      second: true,
    );
    await second.fetchUserId();
    final secondInbox = Inbox(
      graph: second,
      notifier: FakeNotifier(),
      store: MemoryKeyValueStore(),
      now: () => now,
      delay: FakeDelay().call,
    );
    await secondInbox.refresh();

    expect(second.userMailDomain, 'fabrikam.example');
    expect(second.currentUserMail, endsWith('@fabrikam.example'));
    expect(secondInbox.lastRefreshFailed, isFalse);
    expect([?secondInbox.nextMeeting, ...secondInbox.laterToday], hasLength(2));
    expect(secondInbox.summary!.emails, hasLength(3));
    expect(secondInbox.summary!.chats, hasLength(1));

    final firstSubjects = {for (final e in inbox.summary!.emails) e.subject};
    final secondSubjects = {
      for (final e in secondInbox.summary!.emails) e.subject,
    };
    expect(firstSubjects.intersection(secondSubjects), isEmpty);
    final firstSenders = {for (final e in inbox.summary!.emails) e.from};
    final secondSenders = {for (final e in secondInbox.summary!.emails) e.from};
    expect(firstSenders.intersection(secondSenders), isEmpty);
  });
}
