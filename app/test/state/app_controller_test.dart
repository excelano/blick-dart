// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/id_token.dart';

/// The demo workday of one account, logging the calls the controller's
/// behavior shows in as `<account id>:<call>`.
class RecordingGraph extends DemoGraphApi {
  RecordingGraph(
    this.accountId,
    this.calls, {
    super.now,
    super.domain,
    super.second,
    this.onUnreadEmails,
    this.failPresence = false,
    this.signInRequired = false,
    this.expired,
    this.beforeAction,
    this.beforeEvents,
    this.beforeClearPresence,
  });

  final String accountId;
  final List<String> calls;
  final void Function()? onUnreadEmails;
  final bool failPresence;
  final bool signInRequired;

  /// Whether an action, as opposed to a refresh, finds the session expired.
  final bool Function()? expired;
  final Future<void>? Function()? beforeAction;
  final Future<void>? Function()? beforeEvents;
  final Future<void>? Function()? beforeClearPresence;

  void _record(String call) => calls.add('$accountId:$call');

  @override
  Future<({List<Email> emails, int totalCount})> unreadEmails({int top = 20}) {
    _record('unreadEmails');
    onUnreadEmails?.call();
    if (signInRequired) throw const SignInRequired();
    return super.unreadEmails(top: top);
  }

  @override
  Future<List<Meeting>> eventsInRange(DateTime start, DateTime end) async {
    await beforeEvents?.call();
    return super.eventsInRange(start, end);
  }

  @override
  Future<void> markEmailUnread(String id) async {
    _record('markEmailUnread');
    await beforeAction?.call();
    if (expired?.call() ?? false) throw const SignInRequired();
    return super.markEmailUnread(id);
  }

  @override
  Future<Set<String>> batchMarkRead(List<String> ids) {
    if (expired?.call() ?? false) throw const SignInRequired();
    return super.batchMarkRead(ids);
  }

  @override
  Future<void> refreshPresenceSession({
    required PreferredPresenceStore store,
  }) async => _record('refreshPresenceSession');

  @override
  Future<void> clearSessionPresence() async {
    _record('clearSessionPresence');
    await beforeClearPresence?.call();
  }

  @override
  Future<PresenceApplyResult> applyPreferredPresence(
    Presence presence, {
    required PreferredPresenceStore store,
  }) {
    _record('applyPreferredPresence');
    if (failPresence) throw StateError('refused');
    return super.applyPreferredPresence(presence, store: store);
  }
}

/// Keeps what is pending, as the platform notifier would, and logs the calls
/// whose order matters.
class RecordingNotifier implements Notifier {
  RecordingNotifier(this.calls, {this.failBrief = false});

  final List<String> calls;
  final bool failBrief;
  final Set<String> pending = {};
  final List<LocalNotification> briefs = [];

  @override
  Future<void> scheduleMeetingReminders(List<LocalNotification> r) async {}
  @override
  Future<void> clearMeetingReminders() async {}
  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async {}
  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async {
    if (failBrief) throw StateError('no notification daemon');
    briefs.add(brief);
  }

  @override
  Future<void> cancelDailyBrief() async {}
  @override
  Future<void> schedule(LocalNotification notification) async =>
      pending.add(notification.id);
  @override
  Future<void> cancel(String id) async {
    pending.remove(id);
    calls.add('cancel:$id');
  }

  @override
  Future<void> cancelPending(String id) async {
    pending.remove(id);
    calls.add('cancelPending:$id');
  }

  @override
  Future<void> rearm() async => calls.add('rearm');
  @override
  Future<void> cancelAll() async {}
}

class _RefusingTokenStore implements TokenStore {
  _RefusingTokenStore(this._inner, this._refuses);

  final TokenStore _inner;
  final bool Function() _refuses;

  @override
  Future<TokenSet?> read() => _inner.read();

  @override
  Future<void> write(TokenSet tokens) => _inner.write(tokens);

  @override
  Future<void> clear() =>
      _refuses() ? throw StateError('keyring locked') : _inner.clear();
}

final _tokens = TokenSet(
  accessToken: 'a',
  refreshToken: 'r',
  expiresAt: DateTime.utc(2030),
);
final _l10n = lookupAppLocalizations(const Locale('en'));

Account _account(String id, String domain) => Account(
  id: id,
  registration: Registration.published,
  tenantId: 'tenant-$id',
  objectId: 'object-$id',
  address: 'alex.morgan@$domain',
  name: 'Alex Morgan',
);

final _domains = {'a': 'northwind.example', 'b': 'tailspin.example'};

void main() {
  setUpAll(() => useLocalTimeZone(null));

  late DateTime now;
  late List<String> calls;
  late Settings settings;
  late Map<String, MemoryTokenStore> tokens;
  late Accounts accounts;
  late RecordingNotifier notifier;
  late AppController controller;
  late Set<String> failPresence;
  late Set<String> signInRequired;
  late Set<String> expired;
  late Set<String> refuseClear;
  late Map<String, Completer<void>> holdEvents;
  late Map<String, Completer<void>> holdActions;
  late Map<String, Completer<void>> holdClearPresence;
  late List<TokenSet> signIns;
  bool? remindersAtFirstRead;

  setUp(() {
    now = DateTime(2026, 11, 26, 10);
    calls = [];
    remindersAtFirstRead = null;
    failPresence = {};
    signInRequired = {};
    expired = {};
    refuseClear = {};
    holdEvents = {};
    holdActions = {};
    holdClearPresence = {};
    signIns = [];
    settings = Settings(MemoryKeyValueStore());
    tokens = {};
    notifier = RecordingNotifier(calls);
  });

  Future<void> open(
    WidgetTester tester, {
    List<String> ids = const ['a', 'b'],
    bool viewAll = false,
    bool background = false,
  }) async {
    final store = MemoryKeyValueStore();
    final list = AccountList(store);
    for (final id in ids) {
      await list.add(_account(id, _domains[id]!));
      tokens[id] = MemoryTokenStore(_tokens);
    }
    if (!viewAll) await list.setViewed(ids.first);
    accounts = Accounts(
      store: store,
      tokenStoreFor: (id) => _RefusingTokenStore(
        tokens.putIfAbsent(id, MemoryTokenStore.new),
        () => refuseClear.contains(id),
      ),
      openBrowser: (_) async {},
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          signIns.removeAt(0),
    );
    await accounts.load();
    controller = AppController(
      accounts: accounts,
      settings: settings,
      l10n: _l10n,
      notifier: notifier,
      store: store,
      now: () => now,
      makeGraph: (session) {
        final id = session.account.id;
        return RecordingGraph(
          id,
          calls,
          now: () => now,
          domain: session.account.address.split('@').last,
          second: id == 'b',
          failPresence: failPresence.contains(id),
          signInRequired: signInRequired.contains(id),
          expired: () => expired.contains(id),
          beforeAction: () => holdActions[id]?.future,
          beforeEvents: () => holdEvents[id]?.future,
          beforeClearPresence: () => holdClearPresence[id]?.future,
          onUnreadEmails: () => remindersAtFirstRead ??=
              controller.inbox?.preferences.meetingReminders,
        );
      },
    );
    if (background) {
      await controller.refreshInBackground();
    } else {
      controller.start();
    }
    await tester.pump();
  }

  Session sessionOf(String id) =>
      accounts.sessions.firstWhere((s) => s.account.id == id);

  Inbox inboxOf(String id) => controller.openInboxes
      .firstWhere((open) => open.session.account.id == id)
      .inbox;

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

  testWidgets('a background refresh loads every signed-in account once, '
      'without timers and without counting as the user', (tester) async {
    settings.meetingReminders = true;
    await open(tester, background: true);

    expect(count('a:unreadEmails'), 1);
    expect(count('b:unreadEmails'), 1);
    expect(count('a:refreshPresenceSession'), 0);
    expect(controller.userPresent, isFalse);
    expect(notifier.pending, isNotEmpty);
    await advance(tester, const Duration(minutes: 6));
    expect(count('a:unreadEmails'), 1);
    controller.dispose();
  });

  testWidgets('the Bogenzeit clock takes the scale, precision and civil time '
      'from the settings', (tester) async {
    await open(tester, ids: ['a']);
    settings
      ..useBogenzeit = true
      ..bogenzeitLatitude = 29.76
      ..bogenzeitLongitude = -95.37
      ..bogenzeitScale = Scale.kiloseconds
      ..bogenzeitPrecision = Precision.high
      ..bogenzeitHidesCivilTime = true;
    await tester.pump();

    final clock = inboxOf('a').preferences.solarClock!;
    expect(clock, controller.solarClock);
    expect(clock.scale, Scale.kiloseconds);
    expect(clock.precision, Precision.high);
    expect(clock.hidesCivilTime, isTrue);
    await finish(tester);
  });

  testWidgets('a background refresh of a running app refreshes its inboxes '
      'without counting as the user', (tester) async {
    await open(tester, ids: ['a']);
    controller.windowFocusLost();
    await advance(tester, const Duration(minutes: 16));
    final before = count('a:unreadEmails');
    final inbox = inboxOf('a');

    await controller.refreshInBackground();

    expect(inboxOf('a'), same(inbox));
    expect(count('a:unreadEmails'), before + 1);
    expect(controller.userPresent, isFalse);
    await finish(tester);
  });

  group('one account', () {
    testWidgets('settings reach the inbox before its first refresh', (
      tester,
    ) async {
      settings.meetingReminders = true;
      await open(tester, ids: ['a']);

      expect(controller.inbox, isNotNull);
      expect(remindersAtFirstRead, isTrue);
      expect(notifier.pending, isNotEmpty);
      await finish(tester);
    });

    testWidgets('the timers refresh and tick while open and stop with the '
        'last account', (tester) async {
      await open(tester, ids: ['a']);
      expect(count('a:unreadEmails'), 1);

      await advance(tester, const Duration(seconds: 30));
      expect(controller.clock.value, now);
      await advance(tester, const Duration(minutes: 5));
      expect(count('a:unreadEmails'), 2);

      await controller.removeAccount('a');
      await tester.pump();
      final ticked = controller.clock.value;
      await advance(tester, const Duration(minutes: 10));
      expect(count('a:unreadEmails'), 2);
      expect(controller.clock.value, ticked);
      await finish(tester);
    });

    testWidgets('a failed action shows the banner on the inbox it ran on', (
      tester,
    ) async {
      await open(tester, ids: ['a']);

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
      await open(tester, ids: ['a']);

      await controller.run<void>(
        (inbox) => Future.error(const SignInRequired()),
      );
      await tester.pump();

      expect(controller.inbox, isNull);
      expect(sessionOf('a').state, SessionState.signedOut);
      expect(sessionOf('a').error?.problem, SessionProblem.sessionExpired);
      await expectLater(
        controller.guard<void>((inbox) async {}),
        throwsA(isA<SignInRequired>()),
      );
      await finish(tester);
    });

    testWidgets('the user counts as present for 15 minutes after focus or an '
        'action', (tester) async {
      await open(tester, ids: ['a']);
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
      await open(tester, ids: ['a']);
      expect(controller.windowFocused, isFalse);
      expect(controller.userPresent, isTrue);
      await advance(tester, const Duration(minutes: 16));
      expect(controller.userPresent, isFalse);
      await finish(tester);
    });

    testWidgets('work the app starts itself does not count as the user', (
      tester,
    ) async {
      await open(tester, ids: ['a']);
      await advance(tester, const Duration(minutes: 16));
      await controller.run((inbox) async {}, byUser: false);
      await controller.guard((inbox) async {}, byUser: false);
      expect(controller.userPresent, isFalse);
      await finish(tester);
    });

    testWidgets('an absent user is not kept Available by the refresh timer', (
      tester,
    ) async {
      await open(tester, ids: ['a']);
      expect(count('a:refreshPresenceSession'), 1);

      controller.windowFocusLost();
      await advance(tester, const Duration(minutes: 5));
      expect(count('a:refreshPresenceSession'), 2);
      await advance(tester, const Duration(minutes: 15));
      final before = count('a:refreshPresenceSession');
      await advance(tester, const Duration(minutes: 5));

      expect(count('a:unreadEmails'), greaterThan(before));
      expect(count('a:refreshPresenceSession'), before);
      await finish(tester);
    });

    testWidgets('a jump in the wall clock re-arms notifications and '
        'refreshes', (tester) async {
      await open(tester, ids: ['a']);
      await advance(tester, const Duration(seconds: 30));
      expect(calls, isNot(contains('rearm')));
      final refreshes = count('a:unreadEmails');

      now = now.add(const Duration(minutes: 40));
      await advance(tester, const Duration(seconds: 30));

      expect(calls, contains('rearm'));
      expect(
        calls.indexOf('rearm'),
        lessThan(calls.lastIndexOf('a:unreadEmails')),
      );
      expect(count('a:unreadEmails'), refreshes + 1);
      expect(controller.clock.value, now);
      await finish(tester);
    });

    testWidgets('a refresh that runs first after a resume re-arms before it '
        'reads', (tester) async {
      await open(tester, ids: ['a']);
      await advance(tester, const Duration(minutes: 4, seconds: 45));
      final before = calls.length;

      now = now.add(const Duration(minutes: 40));
      await advance(tester, const Duration(seconds: 15));

      final since = calls.sublist(before);
      expect(since.where((call) => call == 'rearm'), hasLength(1));
      expect(since, contains('a:unreadEmails'));
      expect(since.indexOf('rearm'), lessThan(since.indexOf('a:unreadEmails')));
      await finish(tester);
    });

    testWidgets('removing an account does not wait long for the network', (
      tester,
    ) async {
      await open(tester, ids: ['a']);
      final hung = holdClearPresence['a'] = Completer<void>();

      unawaited(controller.removeAccount('a'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(calls, contains('a:clearSessionPresence'));
      expect(accounts.sessions, isEmpty);
      expect(await tokens['a']!.read(), isNull);
      hung.complete();
      await finish(tester);
    });

    testWidgets('removing the last account leaves no inbox', (tester) async {
      await open(tester, ids: ['a']);

      await controller.removeAccount('a');
      await tester.pump();

      expect(controller.inbox, isNull);
      expect(controller.openInboxes, isEmpty);
      expect(accounts.sessions, isEmpty);
      expect(await tokens['a']!.read(), isNull);
      await finish(tester);
    });
  });

  group('two accounts', () {
    testWidgets(
      'every signed-in account gets an inbox and refreshes on the timer',
      (tester) async {
        await open(tester);

        expect(controller.openInboxes.map((open) => open.session.account.id), [
          'a',
          'b',
        ]);
        expect(count('a:unreadEmails'), 1);
        expect(count('b:unreadEmails'), 1);

        await advance(tester, const Duration(minutes: 5));
        expect(count('a:unreadEmails'), 2);
        expect(count('b:unreadEmails'), 2);

        await controller.refresh();
        expect(count('a:unreadEmails'), 3);
        expect(count('b:unreadEmails'), 3);
        await finish(tester);
      },
    );

    testWidgets("inbox is the viewed account's and follows the view", (
      tester,
    ) async {
      await open(tester);
      expect(controller.inbox, same(inboxOf('a')));
      var notified = 0;
      controller.addListener(() => notified++);

      await accounts.view('b');
      expect(controller.inbox, same(inboxOf('b')));
      expect(notified, greaterThan(0));
      expect(count('b:unreadEmails'), 1);

      await advance(tester, const Duration(minutes: 1));
      await accounts.view('a');
      await tester.pump();
      expect(controller.inbox, same(inboxOf('a')));
      expect(count('a:unreadEmails'), 2);
      expect(count('b:unreadEmails'), 1);
      await finish(tester);
    });

    testWidgets('SignInRequired from one account leaves the other open', (
      tester,
    ) async {
      signInRequired = {'b'};
      await open(tester);
      await tester.pump();

      expect(sessionOf('b').state, SessionState.signedOut);
      expect(sessionOf('b').error?.problem, SessionProblem.sessionExpired);
      expect(sessionOf('a').state, SessionState.signedIn);
      expect(controller.openInboxes.map((open) => open.session.account.id), [
        'a',
      ]);
      expect(controller.inbox, isNotNull);
      await finish(tester);
    });

    testWidgets('presence goes to every account', (tester) async {
      await open(tester);

      await controller.setPresence(Presence.busy);
      expect(inboxOf('a').currentPresence, Presence.busy);
      expect(inboxOf('b').currentPresence, Presence.busy);

      await controller.toggleOutOfOffice();
      expect(inboxOf('a').isOutOfOffice, isTrue);
      expect(inboxOf('b').isOutOfOffice, isTrue);

      await controller.setStatusMessage('In the lab');
      expect(inboxOf('a').customStatusMessage, 'In the lab');
      expect(inboxOf('b').customStatusMessage, 'In the lab');
      expect(controller.inbox!.transientMessage, isNull);
      await finish(tester);
    });

    testWidgets('a presence change that fails on one account names it in the '
        'banner', (tester) async {
      failPresence = {'b'};
      await open(tester);

      await controller.setPresence(Presence.busy);

      expect(inboxOf('a').currentPresence, Presence.busy);
      expect(
        controller.inbox!.transientMessage?.text,
        _l10n.presenceFailedFor('tailspin'),
      );
      expect(controller.inbox!.transientMessage?.kind, TransientKind.error);
      await finish(tester);
    });

    testWidgets('removing the viewed account views the first remaining', (
      tester,
    ) async {
      await open(tester);
      await accounts.view('b');

      await controller.removeAccount('b');
      await tester.pump();

      expect(accounts.viewed?.account.id, 'a');
      expect(controller.inbox, same(inboxOf('a')));
      expect(controller.openInboxes.map((open) => open.session.account.id), [
        'a',
      ]);
      await finish(tester);
    });

    testWidgets('removing an account ends its presence session, then resets '
        'it', (tester) async {
      settings.meetingReminders = true;
      await open(tester);
      final removed = inboxOf('a');
      final kept = notifier.pending.where((id) => id.endsWith('@b')).toSet();
      expect(notifier.pending.where((id) => id.endsWith('@a')), isNotEmpty);
      expect(kept, isNotEmpty);

      await controller.removeAccount('a');
      await tester.pump();

      expect(removed.summary, isNull);
      expect(
        calls.indexOf('a:clearSessionPresence'),
        lessThan(
          calls.indexWhere((c) => c.startsWith('cancel:') && c.endsWith('@a')),
        ),
      );
      expect(calls, isNot(contains('b:clearSessionPresence')));
      expect(notifier.pending, kept);
      expect(inboxOf('b').summary, isNotNull);
      await finish(tester);
    });

    testWidgets('one morning brief covers both accounts', (tester) async {
      settings.morningBrief = true;
      await open(tester);
      await controller.refresh();

      final unread = controller.openInboxes.fold(
        0,
        (sum, open) => sum + open.inbox.summary!.totalUnreadEmails,
      );
      expect(notifier.briefs.last.body, contains('$unread unread emails'));

      final onlyA = inboxOf('a').summary!.totalUnreadEmails;
      await controller.removeAccount('b');
      expect(notifier.briefs.last.body, contains('$onlyA unread emails'));
      await finish(tester);
    });

    testWidgets('a settings change reschedules the brief', (tester) async {
      await open(tester);
      expect(notifier.briefs, isEmpty);

      settings.morningBrief = true;
      await tester.pump();

      expect(notifier.briefs, hasLength(1));
      await finish(tester);
    });

    testWidgets('a brief the notifier refuses does not fail the refresh', (
      tester,
    ) async {
      notifier = RecordingNotifier(calls, failBrief: true);
      settings.morningBrief = true;
      await open(tester);

      await controller.refresh();

      expect(inboxOf('a').lastRefreshFailed, isFalse);
      expect(controller.inbox!.transientMessage, isNull);
      await finish(tester);
    });

    testWidgets('a brief still reading a removed account is replaced', (
      tester,
    ) async {
      await open(tester);
      final onlyA = inboxOf('a').summary!.totalUnreadEmails;
      final held = holdEvents['b'] = Completer<void>();
      settings.morningBrief = true;
      await tester.pump();

      final removal = controller.removeAccount('b');
      await tester.pump();
      held.complete();
      await removal;
      await tester.pump();

      expect(notifier.briefs.last.body, contains('$onlyA unread emails'));
      await finish(tester);
    });

    testWidgets('a removal the keyring refuses keeps the account open', (
      tester,
    ) async {
      await open(tester);
      refuseClear = {'b'};

      await controller.removeAccount('b');
      await tester.pump();

      expect(sessionOf('b').state, SessionState.signedIn);
      expect(controller.openInboxes.map((open) => open.session.account.id), [
        'a',
        'b',
      ]);
      expect(
        controller.inbox!.transientMessage?.text,
        _l10n.removeAccountFailed,
      );
      expect(controller.inbox!.transientMessage?.kind, TransientKind.error);
      await finish(tester);
    });

    testWidgets(
      'a second remove of the same account while the first runs does nothing',
      (tester) async {
        await open(tester);

        await Future.wait([
          controller.removeAccount('b'),
          controller.removeAccount('b'),
        ]);
        await tester.pump();

        expect(count('b:clearSessionPresence'), 1);
        expect(accounts.sessions.map((s) => s.account.id), ['a']);
        await finish(tester);
      },
    );

    testWidgets('a late SignInRequired from a closed inbox leaves the account '
        'signed back in', (tester) async {
      await open(tester);
      final gate = Completer<void>();
      final pending = controller.run<void>((inbox) async {
        await gate.future;
        throw const SignInRequired();
      });

      sessionOf('a').signInRequired();
      await tester.pump();
      expect(controller.inbox, isNull);
      await sessionOf('a').restore();
      await tester.pump();
      final reopened = controller.inbox;
      expect(reopened, isNotNull);

      gate.complete();
      await pending;
      await tester.pump();

      expect(sessionOf('a').state, SessionState.signedIn);
      expect(controller.inbox, same(reopened));
      await finish(tester);
    });

    testWidgets('an account added at runtime gets an inbox and the view', (
      tester,
    ) async {
      await open(tester);
      signIns = [
        TokenSet(
          accessToken: 'a',
          refreshToken: 'r',
          expiresAt: DateTime.utc(2030),
          idToken: fakeIdToken({
            'tid': 'tenant-c',
            'oid': 'object-c',
            'preferred_username': 'alex.morgan@fabrikam.example',
            'name': 'Alex Morgan',
          }),
        ),
      ];

      await accounts.add();
      await tester.pump();

      final added = accounts.viewed!.account.id;
      expect(controller.openInboxes, hasLength(3));
      expect(controller.inbox, same(inboxOf(added)));
      expect(count('$added:unreadEmails'), 1);
      await finish(tester);
    });

    testWidgets('a notification click views its account and opens it', (
      tester,
    ) async {
      await open(tester);
      final notification = LocalNotification(
        id: 'blick.reminder.1',
        title: 'Lunch',
        body: 'Soon',
        group: 'blick.reminders',
        payload: {'account': 'b'},
      );
      expect(accounts.viewed!.account.id, 'a');

      await controller.openNotification(notification);

      expect(accounts.viewed!.account.id, 'b');
      expect(controller.notificationToOpen.value, same(notification));
      await finish(tester);
    });

    testWidgets('a notification for a removed account opens nothing', (
      tester,
    ) async {
      await open(tester);
      await controller.removeAccount('b');
      await tester.pump();
      final notification = LocalNotification(
        id: 'blick.reminder.1',
        title: 'Lunch',
        body: 'Soon',
        group: 'blick.reminders',
        payload: {'account': 'b'},
      );

      await controller.openNotification(notification);

      expect(accounts.viewed!.account.id, 'a');
      expect(controller.notificationToOpen.value, isNull);
      await finish(tester);
    });

    testWidgets('with the viewed account signed out, Out of Office follows '
        'the first open inbox', (tester) async {
      await open(tester);
      sessionOf('a').signInRequired();
      await tester.pump();

      await controller.toggleOutOfOffice();

      expect(inboxOf('b').isOutOfOffice, isTrue);
      await finish(tester);
    });

    testWidgets('a notification for a signed-out account views it and opens '
        'nothing', (tester) async {
      await open(tester);
      sessionOf('b').signInRequired();
      await tester.pump();

      await controller.openNotification(
        LocalNotification(
          id: 'blick.reminder.1',
          title: 'Lunch',
          body: 'Soon',
          group: 'blick.reminders',
          payload: {'account': 'b'},
        ),
      );

      expect(accounts.viewed!.account.id, 'b');
      expect(controller.notificationToOpen.value, isNull);
      await finish(tester);
    });
  });

  group('all accounts', () {
    LocalNotification reminderFor(String id) => LocalNotification(
      id: 'blick.reminder.1',
      title: 'Lunch',
      body: 'Soon',
      group: 'blick.reminders',
      payload: {'account': id},
    );

    int unreadIn(Workday? workday) => workday!.summary!.totalUnreadEmails;

    testWidgets('while viewing all, the workday merges every open inbox', (
      tester,
    ) async {
      await open(tester, viewAll: true);

      final workday = controller.workday;
      expect(workday, isA<MergedWorkday>());
      expect(controller.inbox, isNull);
      expect(
        unreadIn(workday),
        unreadIn(inboxOf('a')) + unreadIn(inboxOf('b')),
      );
      final email = inboxOf('b').summary!.emails.first;
      expect(workday!.accountIdOfEmail(email.id), 'b');

      await accounts.view('a');
      expect(controller.workday, same(inboxOf('a')));
      await accounts.viewAll();
      expect(controller.workday, isA<MergedWorkday>());
      await finish(tester);
    });

    testWidgets('the merged workday is rebuilt when an account signs out', (
      tester,
    ) async {
      await open(tester, viewAll: true);
      final before = controller.workday!;
      var heardAfterDispose = false;
      final read = inboxOf('a').summary!.emails.first;
      await before.markRead(read.id);

      sessionOf('b').signInRequired();
      await tester.pump();

      final after = controller.workday;
      expect(after, isA<MergedWorkday>());
      expect(after, isNot(same(before)));
      expect(after!.accountIdOfEmail(read.id), 'a');
      expect(unreadIn(after), unreadIn(inboxOf('a')));
      before.addListener(() => heardAfterDispose = true);
      inboxOf('a').showTransientMessage('x', TransientKind.info);
      expect(heardAfterDispose, isFalse);

      sessionOf('a').signInRequired();
      await tester.pump();
      expect(controller.workday, isNull);
      await finish(tester);
    });

    testWidgets('Out of Office on one account and not another reads as '
        'mixed presence', (tester) async {
      await open(tester, viewAll: true);
      await controller.setPresence(Presence.available);
      expect(controller.mixedPresences, isEmpty);

      await inboxOf('a').setOutOfOffice(true);
      expect(
        [
          for (final account in controller.mixedPresences)
            (account.presence, account.isOutOfOffice),
        ],
        [
          (inboxOf('a').currentPresence, true),
          (inboxOf('b').currentPresence, false),
        ],
      );

      await inboxOf('b').setPresence(Presence.busy);
      await inboxOf('b').setOutOfOffice(true);
      expect(controller.mixedPresences, isEmpty);
      await finish(tester);
    });

    testWidgets('run acts on the merged workday while viewing all', (
      tester,
    ) async {
      await open(tester, viewAll: true);
      final merged = controller.workday!;
      Workday? ranOn;
      await controller.run((workday) async => ranOn = workday);
      expect(ranOn, same(merged));

      expired = {'b'};
      final email = inboxOf('b').summary!.emails.first;
      final result = await controller.run((workday) async {
        await workday.markUnread(email);
        return true;
      });
      await tester.pump();

      expect(result, isNull);
      expect(sessionOf('b').state, SessionState.signedOut);
      expect(sessionOf('a').state, SessionState.signedIn);
      expect(merged.transientMessage, isNull);
      expect(controller.workday!.transientMessage, isNull);
      await finish(tester);
    });

    testWidgets('a SignInRequired from a bulk action across every account '
        'signs out only that account', (tester) async {
      await open(tester, viewAll: true);
      expired = {'b'};

      await controller.run((workday) => workday.markAllVisibleRead());
      await tester.pump();

      expect(sessionOf('b').state, SessionState.signedOut);
      expect(sessionOf('a').state, SessionState.signedIn);
      expect(inboxOf('a').summary!.emails, isEmpty);
      await finish(tester);
    });

    testWidgets('a late sign-in report from a replaced merged workday is '
        'ignored', (tester) async {
      await open(tester, viewAll: true);
      final email = inboxOf('b').summary!.emails.first;
      final held = holdActions['b'] = Completer<void>();
      final pending = controller.run((workday) => workday.markUnread(email));
      await tester.pump();

      sessionOf('b').signInRequired();
      await tester.pump();
      await sessionOf('b').restore();
      await tester.pump();
      expired = {'b'};
      held.complete();
      await pending;
      await tester.pump();

      expect(sessionOf('b').state, SessionState.signedIn);
      await finish(tester);
    });

    testWidgets('a failure from a merged workday rebuilt mid-call shows on '
        'the current one', (tester) async {
      await open(tester, viewAll: true);
      final gate = Completer<void>();
      final pending = controller.run<void>((workday) async {
        await gate.future;
        throw StateError('refused');
      });

      sessionOf('b').signInRequired();
      await tester.pump();
      gate.complete();
      await pending;

      expect(controller.workday!.transientMessage?.text, _l10n.actionFailed);
      await finish(tester);
    });

    testWidgets('viewing all refreshes the stale inboxes', (tester) async {
      await open(tester);
      await advance(tester, const Duration(minutes: 1));

      await accounts.viewAll();
      await tester.pump();

      expect(count('a:unreadEmails'), 2);
      expect(count('b:unreadEmails'), 2);
      await finish(tester);
    });

    testWidgets("email to chat goes from the email's own account", (
      tester,
    ) async {
      await open(tester, viewAll: true);
      final email = inboxOf('b').summary!.emails.first;
      Inbox? ranOn;

      await controller.guardOwnerOfEmail(
        email.id,
        (inbox) async => ranOn = inbox,
      );
      expect(ranOn, same(inboxOf('b')));
      await expectLater(
        controller.guardOwnerOfEmail('unknown', (inbox) async {}),
        throwsA(isA<StateError>()),
      );

      await accounts.view('a');
      await controller.guardOwnerOfEmail(
        email.id,
        (inbox) async => ranOn = inbox,
      );
      expect(ranOn, same(inboxOf('a')));
      await finish(tester);
    });

    testWidgets('guardInbox runs on that account and returns it to sign-in', (
      tester,
    ) async {
      await open(tester, viewAll: true);
      final email = inboxOf('b').summary!.emails.first;

      await controller.guardInbox('a', (inbox) async {
        expect(inbox, same(inboxOf('a')));
      });
      expired = {'b'};
      await expectLater(
        controller.guardInbox('b', (inbox) => inbox.markUnread(email)),
        throwsA(isA<SignInRequired>()),
      );
      await tester.pump();

      expect(sessionOf('b').state, SessionState.signedOut);
      expect(sessionOf('a').state, SessionState.signedIn);
      expect(controller.inboxFor('b'), isNull);
      expect(controller.inboxFor('a'), same(inboxOf('a')));
      await finish(tester);
    });

    testWidgets('a failure banner while viewing all shows on the workday', (
      tester,
    ) async {
      failPresence = {'b'};
      await open(tester, viewAll: true);

      await controller.setPresence(Presence.busy);

      expect(
        controller.workday!.transientMessage?.text,
        _l10n.presenceFailedFor('tailspin'),
      );
      await finish(tester);
    });

    testWidgets('a notification click while viewing all keeps the owner of '
        'an email no list holds', (tester) async {
      await open(tester, viewAll: true);
      final email = inboxOf('b').summary!.emails.first;
      await inboxOf('b').markRead(email.id);
      await accounts.view('a');
      await accounts.viewAll();
      await tester.pump();
      expect(controller.workday!.accountIdOfEmail(email.id), isNull);

      await controller.openNotification(
        LocalNotification(
          id: 'blick.message.mail.${email.id}@b',
          title: email.from,
          body: email.preview,
          group: 'blick.mail',
          payload: {'account': 'b', 'emailId': email.id},
        ),
      );

      expect(controller.workday!.accountIdOfEmail(email.id), 'b');
      await controller.guard((workday) => workday.fetchEmailContent(email.id));
      await finish(tester);
    });

    testWidgets('a notification click while viewing all keeps all accounts', (
      tester,
    ) async {
      await open(tester, viewAll: true);
      final notification = reminderFor('b');

      await controller.openNotification(notification);

      expect(accounts.viewingAll, isTrue);
      expect(controller.notificationToOpen.value, same(notification));
      await finish(tester);
    });
  });
}
