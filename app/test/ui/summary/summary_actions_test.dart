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

  Future<void> open(List<String> domains) async {
    final accounts = await loadAccounts([
      for (final domain in domains) testAccount(domain),
    ]);
    controller = startController(accounts, now: testNow);
    actions = SummaryActions(controller);
  }

  Future<void> finish(WidgetTester tester) async {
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
}
