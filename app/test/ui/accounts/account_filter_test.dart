// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/ui/accounts/account_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/accounts.dart';
import '../screen_test_support.dart';

void main() {
  Future<void> pumpFilter(WidgetTester tester, Accounts accounts) => pumpScreen(
    tester,
    Scaffold(
      appBar: AppBar(title: AccountFilter(accounts: accounts)),
    ),
  );

  testWidgets('the filter is hidden with one account', (tester) async {
    final accounts = await loadAccounts([testAccount(northwind)]);
    await pumpFilter(tester, accounts);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  testWidgets('picking an account in the filter views it', (tester) async {
    final accounts = await loadAccounts([
      testAccount(northwind),
      testAccount(tailspin),
    ]);
    await pumpFilter(tester, accounts);
    expect(find.text('northwind'), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tailspin').last);
    await tester.pumpAndSettle();

    expect(accounts.viewed?.account.id, tailspin);
    expect(find.text('tailspin'), findsOneWidget);
  });

  testWidgets('a signed-out account shows a warning', (tester) async {
    final accounts = await loadAccounts(
      [testAccount(northwind), testAccount(tailspin)],
      signedOut: {northwind},
      signIn: (registration, {required openBrowser, loginHint, cancel}) async =>
          tokensFor(testAccount(northwind)),
    );
    await pumpFilter(tester, accounts);
    expect(find.byIcon(Icons.warning_amber), findsWidgets);

    await accounts.sessions.first.signIn();
    await tester.pump();
    expect(find.byIcon(Icons.warning_amber), findsNothing);
  });
}
