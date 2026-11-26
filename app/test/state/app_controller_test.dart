// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The demo workday, logging the calls the controller's behavior shows in.
class RecordingGraph extends DemoGraphApi {
  RecordingGraph(this.calls, {super.now, this.onUnreadEmails});

  final List<String> calls;
  final void Function()? onUnreadEmails;

  @override
  Future<({List<Email> emails, int totalCount})> unreadEmails({int top = 20}) {
    calls.add('unreadEmails');
    onUnreadEmails?.call();
    return super.unreadEmails(top: top);
  }

  @override
  Future<void> refreshPresenceSession({
    required PreferredPresenceStore store,
  }) async => calls.add('refreshPresenceSession');

  @override
  Future<void> clearSessionPresence() async =>
      calls.add('clearSessionPresence');
}

class RecordingNotifier implements Notifier {
  RecordingNotifier(this.calls);

  final List<String> calls;

  @override
  Future<void> scheduleMeetingReminders(List<LocalNotification> r) async =>
      calls.add('scheduleMeetingReminders');
  @override
  Future<void> clearMeetingReminders() async =>
      calls.add('clearMeetingReminders');
  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async {}
  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async {}
  @override
  Future<void> cancelDailyBrief() async {}
  @override
  Future<void> scheduleEmailReminder(LocalNotification reminder) async {}
  @override
  Future<void> cancelEmailReminder(String id) async {}
  @override
  Future<void> rearm() async => calls.add('rearm');
  @override
  Future<void> cancelAll() async => calls.add('cancelAll');
}

final _tokens = TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
);
final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  late DateTime now;
  late List<String> calls;
  late List<String> clientIds;
  late Settings settings;
  late MemoryTokenStore tokens;
  late Session session;
  late AppController controller;
  bool? remindersAtFirstRead;

  setUp(() {
    now = DateTime(2026, 11, 26, 10);
    calls = [];
    clientIds = [];
    remindersAtFirstRead = null;
    settings = Settings(MemoryKeyValueStore());
    tokens = MemoryTokenStore(_tokens);
    session = Session(
      settings: settings,
      tokenStore: tokens,
      openBrowser: (_) async {},
    );
  });

  Future<void> open(WidgetTester tester) async {
    await session.restore();
    controller = AppController(
      session: session,
      settings: settings,
      l10n: _l10n,
      notifier: RecordingNotifier(calls),
      store: MemoryKeyValueStore(),
      now: () => now,
      makeGraph: () {
        clientIds.add(settings.registration.clientId);
        return RecordingGraph(
          calls,
          now: () => now,
          onUnreadEmails: () => remindersAtFirstRead ??=
              controller.inbox?.preferences.meetingReminders,
        );
      },
    )..start();
    await tester.pump();
  }

  /// Moves the wall clock and the timers together, a second at a time.
  Future<void> advance(WidgetTester tester, Duration by) async {
    for (var i = 0; i < by.inSeconds; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
  }

  int count(String call) => calls.where((c) => c == call).length;

  testWidgets('settings reach the inbox before its first refresh', (
    tester,
  ) async {
    settings.meetingReminders = true;
    await open(tester);

    expect(controller.inbox, isNotNull);
    expect(remindersAtFirstRead, isTrue);
    expect(calls.last, 'scheduleMeetingReminders');
    await finish(tester);
  });

  testWidgets('sign-out ends the presence session, then resets the inbox', (
    tester,
  ) async {
    await open(tester);
    final inbox = controller.inbox!;

    await controller.signOut();
    await tester.pump();

    expect(controller.inbox, isNull);
    expect(inbox.summary, isNull);
    expect(await tokens.read(), isNull);
    expect(calls, containsAllInOrder(['clearSessionPresence', 'cancelAll']));
    await finish(tester);
  });

  testWidgets('a registration change opens a fresh inbox on the new client', (
    tester,
  ) async {
    await open(tester);
    final first = controller.inbox;

    await session.applyRegistration('custom-client', '');
    await tester.pump();
    expect(controller.inbox, isNull);

    await tokens.write(_tokens);
    await session.restore();
    await tester.pump();

    expect(controller.inbox, isNot(same(first)));
    expect(clientIds, [Registration.published.clientId, 'custom-client']);
    await finish(tester);
  });

  testWidgets('the timers refresh and tick while open and stop at sign-out', (
    tester,
  ) async {
    await open(tester);
    expect(count('unreadEmails'), 1);

    await advance(tester, const Duration(seconds: 30));
    expect(controller.clock.value, now);
    await advance(tester, const Duration(minutes: 5));
    expect(count('unreadEmails'), 2);

    await controller.signOut();
    await tester.pump();
    final ticked = controller.clock.value;
    await advance(tester, const Duration(minutes: 10));
    expect(count('unreadEmails'), 2);
    expect(controller.clock.value, ticked);
    await finish(tester);
  });

  testWidgets('a failed action shows the banner on the inbox it ran on', (
    tester,
  ) async {
    await open(tester);

    final result = await controller.run<int>(
      (inbox) => Future.error(StateError('boom')),
    );

    expect(result, isNull);
    expect(controller.inbox!.transientMessage?.text, _l10n.actionFailed);
    expect(controller.inbox!.transientMessage?.kind, TransientKind.error);
    await finish(tester);
  });

  testWidgets('SignInRequired from an action returns to sign-in', (
    tester,
  ) async {
    await open(tester);

    await controller.run<void>((inbox) => Future.error(const SignInRequired()));
    await tester.pump();

    expect(controller.inbox, isNull);
    expect(session.state, SessionState.signedOut);
    expect(session.error?.problem, SessionProblem.sessionExpired);
    await expectLater(
      controller.guard<void>((inbox) async {}),
      throwsA(isA<SignInRequired>()),
    );
    await finish(tester);
  });

  testWidgets('the user counts as present for 15 minutes after focus or an '
      'action', (tester) async {
    await open(tester);
    expect(controller.userPresent, isTrue);

    controller.windowFocusLost();
    await advance(tester, const Duration(minutes: 14));
    expect(controller.userPresent, isTrue);
    await advance(tester, const Duration(minutes: 2));
    expect(controller.userPresent, isFalse);

    await controller.run((inbox) async {});
    expect(controller.userPresent, isTrue);
    await advance(tester, const Duration(minutes: 16));
    expect(controller.userPresent, isFalse);

    controller.windowFocusGained();
    expect(controller.userPresent, isTrue);
    await finish(tester);
  });

  testWidgets('a window that never gets focus stops counting as present', (
    tester,
  ) async {
    await open(tester);
    expect(controller.windowFocused, isFalse);
    expect(controller.userPresent, isTrue);
    await advance(tester, const Duration(minutes: 16));
    expect(controller.userPresent, isFalse);
    await finish(tester);
  });

  testWidgets('work the app starts itself does not count as the user', (
    tester,
  ) async {
    await open(tester);
    await advance(tester, const Duration(minutes: 16));
    await controller.run((inbox) async {}, byUser: false);
    await controller.guard((inbox) async {}, byUser: false);
    expect(controller.userPresent, isFalse);
    await finish(tester);
  });

  testWidgets('an absent user is not kept Available by the refresh timer', (
    tester,
  ) async {
    await open(tester);
    expect(count('refreshPresenceSession'), 1);

    controller.windowFocusLost();
    await advance(tester, const Duration(minutes: 5));
    expect(count('refreshPresenceSession'), 2);
    await advance(tester, const Duration(minutes: 15));
    final before = count('refreshPresenceSession');
    await advance(tester, const Duration(minutes: 5));

    expect(count('unreadEmails'), greaterThan(before));
    expect(count('refreshPresenceSession'), before);
    await finish(tester);
  });

  testWidgets('a jump in the wall clock re-arms notifications and refreshes', (
    tester,
  ) async {
    await open(tester);
    await advance(tester, const Duration(seconds: 30));
    expect(calls, isNot(contains('rearm')));
    final refreshes = count('unreadEmails');

    now = now.add(const Duration(minutes: 40));
    await advance(tester, const Duration(seconds: 30));

    expect(calls, contains('rearm'));
    expect(calls.indexOf('rearm'), lessThan(calls.lastIndexOf('unreadEmails')));
    expect(count('unreadEmails'), refreshes + 1);
    expect(controller.clock.value, now);
    await finish(tester);
  });
}
