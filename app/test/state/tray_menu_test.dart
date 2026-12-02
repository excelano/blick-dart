// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/platform/tray.dart';
import 'package:blick_desktop/state/account_presence.dart';
import 'package:blick_desktop/state/tray_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/summary/summary_test_support.dart';

void main() {
  final now = DateTime(2026, 11, 24, 10);
  final l10n = lookupAppLocalizations(const Locale('en'));
  final joined = <Uri>[];
  final presences = <Presence>[];
  var outOfOffice = 0;
  var refreshes = 0;
  final actions = TrayActions(
    onJoin: joined.add,
    onPresence: presences.add,
    onOutOfOffice: () => outOfOffice++,
    onRefresh: () => refreshes++,
    onShow: () {},
    onQuit: () {},
  );

  setUpAll(() => useLocalTimeZone(null));

  Future<Inbox> refreshedInbox({bool second = false}) async {
    final inbox = Inbox(
      graph: DemoGraphApi(now: () => now, second: second),
      notifier: QuietNotifier(),
      store: MemoryKeyValueStore(),
      now: () => now,
    );
    await inbox.refresh();
    return inbox;
  }

  List<String> labels(List<TrayMenuItem> items) => [
    for (final item in items) item.label,
  ];

  test('the menu leads with the next meeting and the unread counts', () async {
    final inbox = await refreshedInbox();
    final menu = trayMenu(
      l10n,
      inboxes: [inbox],
      viewed: inbox,
      now: now,
      actions: actions,
    );
    final next = inbox.currentMeeting(now)!;

    expect(labels(menu), [
      '${formatTimeOfDay(next.start)} ${next.subject}',
      l10n.trayUnreadSummary(inbox.unreadEmailCount, inbox.unreadChatCount),
      '',
      l10n.trayPresence,
      '',
      l10n.refresh,
      l10n.trayShow,
      l10n.trayQuit,
    ]);
    expect(menu[1].enabled, isFalse);

    menu.first.onTap!();
    expect(joined, [Uri.parse(next.joinUrl!)]);
    menu[5].onTap!();
    expect(refreshes, 1);
  });

  test('the presence submenu checks the current presence', () async {
    final inbox = await refreshedInbox();
    final presence = trayMenu(
      l10n,
      inboxes: [inbox],
      viewed: inbox,
      now: now,
      actions: actions,
    )[3].children;

    expect(labels(presence), [
      l10n.presenceAvailable,
      l10n.presenceBusy,
      l10n.presenceDoNotDisturb,
      l10n.presenceBeRightBack,
      l10n.presenceAway,
      l10n.presenceOffline,
      l10n.outOfOffice,
      '',
      l10n.resetToAuto,
    ]);
    expect(
      [for (final item in presence.take(7)) item.checked],
      [true, false, false, false, false, false, false],
    );

    presence[1].onTap!();
    presence[6].onTap!();
    presence[8].onTap!();
    expect(presences, [Presence.busy, Presence.unknown]);
    expect(outOfOffice, 1);
  });

  test('before the first refresh there is no meeting to join', () {
    final menu = trayMenu(
      l10n,
      inboxes: [],
      viewed: null,
      now: now,
      actions: actions,
    );

    expect(menu.first.label, l10n.trayNoMeetings);
    expect(menu.first.enabled, isFalse);
    expect(menu[3].enabled, isFalse);
    expect(menu[5].enabled, isFalse);
    expect(trayTooltip(l10n, []), l10n.trayTooltip(0));
  });

  test('the tray sums unread across accounts', () async {
    final first = await refreshedInbox();
    final second = await refreshedInbox(second: true);
    final unread = [first, second].fold(
      0,
      (sum, inbox) => sum + inbox.unreadEmailCount + inbox.unreadChatCount,
    );

    final menu = trayMenu(
      l10n,
      inboxes: [first, second],
      viewed: first,
      now: now,
      actions: actions,
    );

    expect(
      menu[1].label,
      l10n.trayUnreadSummary(
        first.unreadEmailCount + second.unreadEmailCount,
        first.unreadChatCount + second.unreadChatCount,
      ),
    );
    expect(trayTooltip(l10n, [first, second]), l10n.trayTooltip(unread));
    expect(unread, greaterThan(first.unreadEmailCount + first.unreadChatCount));
  });

  test('the tray shows the earliest meeting across accounts', () async {
    final first = await refreshedInbox();
    final second = await refreshedInbox(second: true);
    Meeting? upcoming(Inbox inbox) =>
        inbox.currentMeeting(now) ?? inbox.remainingLaterToday(now).firstOrNull;
    final meetings = [upcoming(first)!, upcoming(second)!]
      ..sort((a, b) => a.start.compareTo(b.start));
    expect(meetings[0].subject, isNot(meetings[1].subject));

    for (final inboxes in [
      [first, second],
      [second, first],
    ]) {
      final menu = trayMenu(
        l10n,
        inboxes: inboxes,
        viewed: first,
        now: now,
        actions: actions,
      );
      expect(
        menu.first.label,
        '${formatTimeOfDay(meetings[0].start)} ${meetings[0].subject}',
      );
    }
  });
  test('with the viewed account signed out, presence reads the first open '
      'inbox', () async {
    final first = await refreshedInbox();
    final second = await refreshedInbox(second: true);
    await first.setOutOfOffice(true);
    final presence = trayMenu(
      l10n,
      inboxes: [first, second],
      viewed: null,
      now: now,
      actions: actions,
    )[3];

    expect(presence.enabled, isTrue);
    expect(presence.children[6].checked, isTrue);
  });

  test('the tray reads Mixed when accounts disagree', () async {
    final first = await refreshedInbox();
    final second = await refreshedInbox(second: true);
    await second.setPresence(Presence.busy);
    List<TrayMenuItem> presenceMenu(List<AccountPresence> mixed) => trayMenu(
      l10n,
      inboxes: [first, second],
      viewed: null,
      mixed: mixed,
      now: now,
      actions: actions,
    )[3].children;

    final presence = presenceMenu([
      (label: 'northwind', presence: Presence.available, isOutOfOffice: false),
      (label: 'tailspin', presence: Presence.busy, isOutOfOffice: false),
    ]);

    expect(labels(presence).take(4), [
      l10n.presenceMixed,
      l10n.presenceForAccount('northwind', l10n.presenceAvailable),
      l10n.presenceForAccount('tailspin', l10n.presenceBusy),
      '',
    ]);
    expect(
      [for (final item in presence.take(3)) item.enabled],
      [false, false, false],
    );
    expect(presence.where((item) => item.checked == true), isEmpty);
    presence[5].onTap!();
    expect(presences.last, Presence.busy);

    expect(labels(presenceMenu(const [])).first, l10n.presenceAvailable);
  });
}
