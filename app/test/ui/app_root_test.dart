// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/ui/accounts/account_filter.dart';
import 'package:blick_desktop/ui/app_root.dart';
import 'package:blick_desktop/ui/preview/email_preview.dart';
import 'package:blick_desktop/ui/settings/settings_screen.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:blick_desktop/ui/summary/detail_pane.dart';
import 'package:blick_desktop/ui/summary/summary_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/accounts.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  final now = DateTime(2026, 11, 26, 10);

  Future<AppController> pumpRoot(WidgetTester tester, Accounts accounts) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = startController(accounts, now: now);
    await tester.pumpWidget(BlickApp(home: AppRoot(controller: controller)));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> finish(WidgetTester tester, AppController controller) async {
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  for (final signedIn in [false, true]) {
    testWidgets(
      'Ctrl+Q quits from the ${signedIn ? 'summary' : 'sign-in screen'}',
      (tester) async {
        final controller = await pumpRoot(
          tester,
          await loadAccounts([if (signedIn) testAccount(northwind)]),
        );
        expect(
          find.byType(SignInScreen),
          signedIn ? findsNothing : findsOneWidget,
        );
        var quits = 0;
        controller.onQuit = () => quits++;

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);

        expect(quits, 1);
        await finish(tester, controller);
      },
    );
  }

  testWidgets('no accounts shows first-run sign-in', (tester) async {
    final accounts = await loadAccounts([]);
    final controller = await pumpRoot(tester, accounts);

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(AccountFilter), findsNothing);
    await tester.tap(find.text(_l10n.signInWithMicrosoft));
    await tester.pump();
    expect(accounts.adding, isTrue);

    accounts.cancelAdd();
    await finish(tester, controller);
  });

  testWidgets('a signed-out viewed account shows the reconnect screen with '
      'the filter', (tester) async {
    final accounts = await loadAccounts(
      [testAccount(northwind), testAccount(tailspin)],
      signedOut: {northwind},
    );
    final controller = await pumpRoot(tester, accounts);

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('alex.morgan@$northwind'), findsOneWidget);
    expect(find.byType(AccountFilter), findsOneWidget);

    await accounts.view(tailspin);
    await tester.pumpAndSettle();
    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.byType(AccountFilter), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('viewing all accounts shows the summary while one is signed '
      'out', (tester) async {
    final accounts = await loadAccounts(
      [testAccount(northwind), testAccount(tailspin)],
      signedOut: {northwind},
      viewAll: true,
    );
    final controller = await pumpRoot(tester, accounts);

    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);

    await accounts.view(northwind);
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('alex.morgan@$northwind'), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('viewing all accounts with every one signed out shows the '
      "first one's reconnect screen", (tester) async {
    final accounts = await loadAccounts(
      [testAccount(northwind), testAccount(tailspin)],
      signedOut: {northwind, tailspin},
      viewAll: true,
    );
    final controller = await pumpRoot(tester, accounts);

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('alex.morgan@$northwind'), findsOneWidget);
    expect(find.byType(AccountFilter), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('an account signing out while viewing all keeps the screens '
      'over the summary', (tester) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
      testAccount('fabrikam.example'),
    ], viewAll: true);
    final controller = await pumpRoot(tester, accounts);
    final before = controller.workday;
    unawaited(
      Navigator.of(tester.element(find.byType(SummaryScreen))).push(
        MaterialPageRoute<void>(builder: (_) => const Text('half-written')),
      ),
    );
    await tester.pumpAndSettle();

    accounts.sessions.last.signInRequired();
    await tester.pumpAndSettle();

    expect(controller.workday, isNot(same(before)));
    expect(find.text('half-written'), findsOneWidget);
    await finish(tester, controller);
  });

  testWidgets('viewing another account closes the screens over the summary', (
    tester,
  ) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
    ]);
    final controller = await pumpRoot(tester, accounts);
    await tester.tap(find.byTooltip(_l10n.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await accounts.view(tailspin);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(controller.inbox, isNotNull);

    await finish(tester, controller);
  });

  testWidgets('removing an account in settings removes it everywhere', (
    tester,
  ) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
    ]);
    final controller = await pumpRoot(tester, accounts);
    await tester.tap(find.byTooltip(_l10n.settings));
    await tester.pumpAndSettle();

    final remove = find.byTooltip(_l10n.removeAccount).last;
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.removeAccount).last);
    await tester.pumpAndSettle();

    expect(accounts.sessions.map((s) => s.account.id), [northwind]);
    expect(controller.openInboxes, hasLength(1));
    expect(find.byType(SettingsScreen), findsOneWidget);

    await finish(tester, controller);
  });
  testWidgets("viewing another account clears the pane of the first one's "
      'item', (tester) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
    ]);
    final controller = await pumpRoot(tester, accounts);
    final pane = find.byType(DetailPane);
    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: pane, matching: find.byType(EmailPreview)),
      findsOneWidget,
    );

    await accounts.view(tailspin);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: pane, matching: find.byType(EmailPreview)),
      findsNothing,
    );
    expect(find.text(_l10n.selectMessage), findsOneWidget);
    await finish(tester, controller);
  });

  testWidgets("a notification from another account opens in that account's "
      'pane', (tester) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
    ]);
    final controller = await pumpRoot(tester, accounts);
    final email = controller.openInboxes.last.inbox.summary!.emails.first;

    await controller.openNotification(
      LocalNotification(
        id: 'blick.email.${email.id}',
        title: email.from,
        body: email.preview,
        group: 'blick.email',
        payload: {
          'account': tailspin,
          'emailId': email.id,
          'emailSubject': email.subject,
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(accounts.viewed!.account.id, tailspin);
    expect(
      find.descendant(
        of: find.byType(DetailPane),
        matching: find.text(email.subject),
      ),
      findsWidgets,
    );
    await finish(tester, controller);
  });
  testWidgets('a lone expired account can be removed from the reconnect '
      'screen', (tester) async {
    final accounts = await loadAccounts(
      [testAccount(northwind)],
      signedOut: {northwind},
    );
    final controller = await pumpRoot(tester, accounts);

    await tester.tap(find.text(_l10n.removeAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.removeAccount).last);
    await tester.pumpAndSettle();

    expect(accounts.sessions, isEmpty);
    expect(find.text(_l10n.appTagline), findsOneWidget);
    await finish(tester, controller);
  });
}
