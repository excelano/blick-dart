// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/platform/tray.dart';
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

  Future<Inbox> refreshedInbox() async {
    final inbox = Inbox(
      graph: DemoGraphApi(now: () => now),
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
    final menu = trayMenu(l10n, inbox: inbox, now: now, actions: actions);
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
      inbox: inbox,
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
    final menu = trayMenu(l10n, inbox: null, now: now, actions: actions);

    expect(menu.first.label, l10n.trayNoMeetings);
    expect(menu.first.enabled, isFalse);
    expect(menu[3].enabled, isFalse);
    expect(menu[5].enabled, isFalse);
    expect(trayTooltip(l10n, null), l10n.trayTooltip(0));
  });
}
