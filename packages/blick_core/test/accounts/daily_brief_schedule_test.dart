// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart';
import 'package:timezone/timezone.dart' as tz;

import '../inbox/support.dart';

void main() {
  late tz.Location chicago;
  late DateTime now;
  late FakeNotifier notifier;

  setUpAll(() {
    initializeTimeZones();
    chicago = tz.getLocation('America/Chicago');
  });

  setUp(() {
    now = tz.TZDateTime(chicago, 2026, 11, 26, 10);
    notifier = FakeNotifier();
  });

  DateTime friday(int hour, [int minute = 0]) =>
      tz.TZDateTime(chicago, 2026, 11, 27, hour, minute);

  Future<Inbox> signedIn(
    FakeGraph graph, {
    int unreadEmails = 0,
    int unreadChats = 0,
  }) async {
    graph
      ..emails = [
        for (var i = 0; i < unreadEmails; i++)
          email('e$i', received: tz.TZDateTime(chicago, 2026, 11, 26, 9)),
      ]
      ..chats = [
        for (var i = 0; i < unreadChats; i++)
          chat('c$i', sent: tz.TZDateTime(chicago, 2026, 11, 26, 9)),
      ];
    final inbox = Inbox(
      graph: graph,
      notifier: notifier,
      store: MemoryKeyValueStore(),
      now: () => now,
      delay: FakeDelay().call,
    );
    await inbox.refresh();
    return inbox;
  }

  Future<void> schedule(
    List<({Inbox inbox, String? label})> sources, {
    InboxPreferences preferences = const InboxPreferences(morningBrief: true),
  }) => scheduleDailyBrief(
    notifier: notifier,
    preferences: preferences,
    sources: sources,
    now: now,
  );

  test('an all-day event is not counted as a meeting', () async {
    final graph = FakeGraph()
      ..calendar = [
        Meeting(
          id: 'holiday',
          subject: 'Holiday',
          organizer: 'Ada',
          start: friday(9),
          end: friday(24),
          responseStatus: MeetingResponse.accepted,
          hasConflict: false,
          isAllDay: true,
        ),
      ];
    await schedule([(inbox: await signedIn(graph), label: null)]);
    expect(notifier.brief!.title, isNot(contains('Holiday')));
  });

  test('one account composes the brief from its next day', () async {
    final graph = FakeGraph()
      ..calendar = [
        meeting(
          'b1',
          subject: 'Planning',
          start: friday(9, 30),
          end: friday(10),
        ),
      ];
    final inbox = await signedIn(graph, unreadEmails: 1, unreadChats: 1);

    await schedule([(inbox: inbox, label: null)]);

    final brief = notifier.brief!;
    expect(brief.id, 'blick.brief.next');
    expect(brief.group, 'blick.brief');
    expect(brief.fireAt, friday(7, 30));
    expect(brief.expiresAt, tz.TZDateTime(chicago, 2026, 11, 28));
    expect(brief.title, 'First up: Planning at 9:30 AM');
    expect(brief.body, '1 unread email, 1 unread chat.');
  });

  test('one brief sums unread across accounts', () async {
    final first = await signedIn(FakeGraph(), unreadEmails: 2, unreadChats: 1);
    final second = await signedIn(FakeGraph(), unreadEmails: 3, unreadChats: 2);

    await schedule([
      (inbox: first, label: 'contoso'),
      (inbox: second, label: 'fabrikam'),
    ]);

    expect(notifier.brief!.body, '5 unread emails, 3 unread chats.');
  });

  test(
    'the first meeting across accounts leads, tagged with its account',
    () async {
      final contoso = FakeGraph()
        ..calendar = [
          meeting('a', subject: 'Review', start: friday(11), end: friday(12)),
        ];
      final fabrikam = FakeGraph()
        ..calendar = [
          meeting('b', subject: 'Standup', start: friday(9), end: friday(10)),
        ];

      await schedule([
        (inbox: await signedIn(contoso), label: 'contoso'),
        (inbox: await signedIn(fabrikam), label: 'fabrikam'),
      ]);

      final brief = notifier.brief!;
      expect(brief.title, 'First up: Standup (fabrikam) at 9:00 AM');
      expect(brief.body, startsWith('2 meetings today'));
    },
  );

  test('an account whose calendar read fails is left out', () async {
    final contoso = FakeGraph()
      ..calendar = [
        meeting('a', subject: 'Review', start: friday(11), end: friday(12)),
      ];
    final fabrikam = FakeGraph();
    final failing = await signedIn(fabrikam, unreadEmails: 4);
    fabrikam.failures['eventsInRange'] = GraphError(
      status: 500,
      method: 'GET',
      path: '/me/calendarView',
    );

    await schedule([
      (inbox: await signedIn(contoso), label: 'contoso'),
      (inbox: failing, label: 'fabrikam'),
    ]);

    final brief = notifier.brief!;
    expect(brief.title, 'First up: Review (contoso) at 11:00 AM');
    expect(brief.body, 'no unread emails, no unread chats.');
  });

  test('brief off cancels and schedules nothing', () async {
    final inbox = await signedIn(FakeGraph());
    await schedule([(inbox: inbox, label: null)]);
    expect(notifier.brief, isNotNull);

    await schedule([
      (inbox: inbox, label: null),
    ], preferences: const InboxPreferences());

    expect(notifier.brief, isNull);
  });

  test('no source with a summary means no brief', () async {
    final inbox = Inbox(
      graph: FakeGraph(),
      notifier: notifier,
      store: MemoryKeyValueStore(),
      now: () => now,
      delay: FakeDelay().call,
    );

    await schedule([(inbox: inbox, label: null)]);

    expect(notifier.brief, isNull);
  });

  test('an expired sign-in leaves the other accounts their brief', () async {
    final contoso = FakeGraph()
      ..calendar = [
        meeting('a', subject: 'Review', start: friday(11), end: friday(12)),
      ];
    final expired = FakeGraph();
    final expiredInbox = await signedIn(expired, unreadEmails: 4);
    expired.failures['eventsInRange'] = const SignInRequired();

    await schedule([
      (inbox: await signedIn(contoso, unreadChats: 1), label: 'contoso'),
      (inbox: expiredInbox, label: 'fabrikam'),
    ]);

    final brief = notifier.brief!;
    expect(brief.title, 'First up: Review (contoso) at 11:00 AM');
    expect(brief.body, 'no unread emails, 1 unread chat.');
  });

  test('a lone account whose calendar read fails schedules no brief', () async {
    final graph = FakeGraph();
    final inbox = await signedIn(graph);
    graph.failures['eventsInRange'] = GraphError(
      status: 500,
      method: 'GET',
      path: '/me/calendarView',
    );

    await schedule([(inbox: inbox, label: null)]);

    expect(notifier.brief, isNull);
  });
}
