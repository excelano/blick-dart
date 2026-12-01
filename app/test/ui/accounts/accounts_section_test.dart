// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/ui/accounts/accounts_section.dart';
import 'package:blick_desktop/ui/accounts/add_account_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/accounts.dart';
import '../screen_test_support.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  late List<Registration> signIns;
  late Completer<TokenSet> browser;
  late List<String> removed;

  setUp(() {
    signIns = [];
    removed = [];
  });

  /// Accounts whose browser returns what the test completes [browser] with.
  /// The completer is made inside the test, so its completion runs in the
  /// test's fake-async zone.
  Future<Accounts> load(
    List<Account> list, {
    Set<String> signedOut = const {},
  }) {
    browser = Completer();
    return loadAccounts(
      list,
      signedOut: signedOut,
      signIn: (registration, {required openBrowser, loginHint, cancel}) {
        signIns.add(registration);
        return browser.future;
      },
    );
  }

  Future<void> pumpSection(WidgetTester tester, Accounts accounts) =>
      pumpScreen(
        tester,
        Scaffold(
          body: AccountsSection(accounts: accounts, onRemove: removed.add),
        ),
      );

  testWidgets('a tile per account, with a custom registration named', (
    tester,
  ) async {
    final accounts = await load([
      testAccount(northwind),
      testAccount(
        tailspin,
        registration: Registration.custom(clientId: 'my-client'),
      ),
    ]);
    await pumpSection(tester, accounts);

    expect(find.text('alex.morgan@$northwind'), findsOneWidget);
    expect(find.text('alex.morgan@$tailspin'), findsOneWidget);
    expect(find.text(_l10n.registrationCustom('my-client')), findsOneWidget);
    expect(find.text(_l10n.signIn), findsNothing);
  });

  testWidgets('a signed-out account offers sign-in', (tester) async {
    final accounts = await load(
      [testAccount(northwind)],
      signedOut: {northwind},
    );
    await pumpSection(tester, accounts);

    await tester.tap(find.text(_l10n.signIn));
    await tester.pump();
    browser.complete(tokensFor(testAccount(northwind)));
    await tester.pumpAndSettle();

    expect(signIns, hasLength(1));
    expect(find.text(_l10n.signIn), findsNothing);
  });

  testWidgets('remove asks, then removes the account', (tester) async {
    final accounts = await load([testAccount(northwind)]);
    await pumpSection(tester, accounts);

    await tester.tap(find.byTooltip(_l10n.removeAccount));
    await tester.pumpAndSettle();
    expect(
      find.text(_l10n.removeAccountConfirm('alex.morgan@$northwind')),
      findsOneWidget,
    );
    await tester.tap(find.text(_l10n.cancel));
    await tester.pumpAndSettle();
    expect(removed, isEmpty);

    await tester.tap(find.byTooltip(_l10n.removeAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.removeAccount).last);
    await tester.pumpAndSettle();
    expect(removed, [northwind]);
  });

  testWidgets('add account with a custom client ID calls add with it', (
    tester,
  ) async {
    final accounts = await load([testAccount(northwind)]);
    await pumpSection(tester, accounts);

    await tester.tap(find.text(_l10n.addAccount));
    await tester.pumpAndSettle();
    expect(find.byType(AddAccountDialog), findsOneWidget);
    expect(find.text(_l10n.customRegistrationHelp), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, _l10n.clientIdLabel),
      'my-client',
    );
    await tester.tap(find.text(_l10n.signIn));
    await tester.pump();

    expect(signIns.single.clientId, 'my-client');
    expect(signIns.single.tenant, Registration.published.tenant);
    expect(find.text(_l10n.waitingForBrowser), findsOneWidget);

    browser.complete(tokensFor(testAccount(tailspin)));
    await tester.pumpAndSettle();
    expect(find.byType(AddAccountDialog), findsNothing);
    expect(accounts.sessions, hasLength(2));
    expect(find.text('alex.morgan@$tailspin'), findsOneWidget);
  });

  testWidgets('cancelling the browser wait keeps the dialog open', (
    tester,
  ) async {
    final accounts = await loadAccounts([testAccount(northwind)]);
    await pumpSection(tester, accounts);

    await tester.tap(find.text(_l10n.addAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.signIn));
    await tester.pump();
    await tester.tap(find.text(_l10n.cancel));
    await tester.pumpAndSettle();

    expect(accounts.adding, isFalse);
    expect(find.byType(AddAccountDialog), findsOneWidget);
    expect(find.text(_l10n.waitingForBrowser), findsNothing);
  });

  testWidgets('an already-added error shows its message', (tester) async {
    final accounts = await load([testAccount(northwind)]);
    await pumpSection(tester, accounts);

    await tester.tap(find.text(_l10n.addAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.signIn));
    await tester.pump();
    browser.complete(tokensFor(testAccount(northwind)));
    await tester.pumpAndSettle();

    expect(find.byType(AddAccountDialog), findsOneWidget);
    expect(find.text(_l10n.problemAlreadyAdded), findsOneWidget);
    expect(accounts.sessions, hasLength(1));
  });
}
