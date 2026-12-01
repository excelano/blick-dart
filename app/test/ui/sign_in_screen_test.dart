// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/accounts.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/ui/accounts/account_filter.dart';
import 'package:blick_desktop/ui/accounts/add_account_dialog.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/accounts.dart';
import 'screen_test_support.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  group('first run', () {
    late Accounts accounts;

    Future<void> pumpFirstRun(WidgetTester tester) async {
      accounts = await loadAccounts([]);
      await pumpScreen(tester, SignInScreen(accounts: accounts));
    }

    testWidgets('shows the name, tagline and sign-in button', (tester) async {
      await pumpFirstRun(tester);
      expect(find.text('Blick'), findsOneWidget);
      expect(find.text('Your workday at a glance.'), findsOneWidget);
      expect(find.text('Sign in with Microsoft'), findsOneWidget);
      expect(find.byType(AccountFilter), findsNothing);
    });

    testWidgets('signing in adds an account, and waits until cancelled', (
      tester,
    ) async {
      await pumpFirstRun(tester);
      await tester.tap(find.text('Sign in with Microsoft'));
      await tester.pump();
      expect(accounts.adding, isTrue);
      expect(find.text(_l10n.waitingForBrowser), findsOneWidget);

      await tester.tap(find.text(_l10n.cancel));
      await tester.pumpAndSettle();
      expect(accounts.adding, isFalse);
      expect(find.text(_l10n.waitingForBrowser), findsNothing);
    });

    testWidgets('the gear opens the add-account dialog', (tester) async {
      await pumpFirstRun(tester);
      await tester.tap(find.byTooltip(_l10n.settings));
      await tester.pumpAndSettle();
      expect(find.byType(AddAccountDialog), findsOneWidget);
    });
  });

  group('reconnect', () {
    late Accounts accounts;
    late Session session;

    Future<void> pumpReconnect(WidgetTester tester) async {
      accounts = await loadAccounts(
        [testAccount(northwind), testAccount(tailspin)],
        signedOut: {northwind},
        signIn: (
          registration, {
          required openBrowser,
          loginHint,
          cancel,
        }) async => tokensFor(testAccount(tailspin)),
      );
      session = accounts.viewed!;
      await pumpScreen(
        tester,
        SignInScreen(accounts: accounts, session: session),
      );
    }

    testWidgets('names the account and shows the filter', (tester) async {
      await pumpReconnect(tester);
      expect(find.text('alex.morgan@$northwind'), findsOneWidget);
      expect(find.byType(AccountFilter), findsOneWidget);
    });

    testWidgets('an expired session shows its message', (tester) async {
      await pumpReconnect(tester);
      session.signInRequired();
      await tester.pump();
      expect(find.text(_l10n.problemSessionExpired), findsOneWidget);
    });

    testWidgets('signing in as another account names the right one', (
      tester,
    ) async {
      await pumpReconnect(tester);
      await tester.tap(find.text('Sign in with Microsoft'));
      await tester.pumpAndSettle();
      expect(
        find.text(_l10n.problemWrongAccount('alex.morgan@$northwind')),
        findsOneWidget,
      );
    });
  });
}
