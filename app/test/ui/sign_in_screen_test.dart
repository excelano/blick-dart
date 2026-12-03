// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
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
      await pumpScreen(
        tester,
        SignInScreen(accounts: accounts, onRemove: (_) {}),
      );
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

    testWidgets('offers the sample workday when it is given', (tester) async {
      accounts = await loadAccounts([]);
      var tried = 0;
      await pumpScreen(
        tester,
        SignInScreen(
          accounts: accounts,
          onRemove: (_) {},
          onTrySample: () => tried++,
        ),
      );
      await tester.tap(find.text(_l10n.trySample));
      expect(tried, 1);
    });

    testWidgets('offers no sample workday without it', (tester) async {
      await pumpFirstRun(tester);
      expect(find.text(_l10n.trySample), findsNothing);
    });

    testWidgets('the add-account button opens the dialog', (tester) async {
      await pumpFirstRun(tester);
      await tester.tap(find.byTooltip(_l10n.addAccount));
      await tester.pumpAndSettle();
      expect(find.byType(AddAccountDialog), findsOneWidget);
    });

    testWidgets('opening the add-account dialog clears an earlier error', (
      tester,
    ) async {
      accounts = await loadAccounts(
        [],
        signIn:
            (registration, {required openBrowser, loginHint, cancel}) async =>
                TokenSet(
                  accessToken: 'a',
                  refreshToken: 'r',
                  expiresAt: DateTime.utc(2099),
                ),
      );
      await pumpScreen(
        tester,
        SignInScreen(accounts: accounts, onRemove: (_) {}),
      );
      await tester.tap(find.text('Sign in with Microsoft'));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.problemNoIdentity), findsOneWidget);

      await tester.tap(find.byTooltip(_l10n.addAccount));
      await tester.pumpAndSettle();

      expect(find.byType(AddAccountDialog), findsOneWidget);
      expect(find.text(_l10n.problemNoIdentity), findsNothing);
    });
  });

  group('reconnect', () {
    late Accounts accounts;
    late Session session;
    late List<String> removed;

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
      removed = [];
      await pumpScreen(
        tester,
        SignInScreen(
          accounts: accounts,
          session: session,
          onRemove: removed.add,
        ),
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

    testWidgets('the account can be removed after confirming', (tester) async {
      await pumpReconnect(tester);
      await tester.tap(find.text(_l10n.removeAccount));
      await tester.pumpAndSettle();
      expect(
        find.text(_l10n.removeAccountConfirm('alex.morgan@$northwind')),
        findsOneWidget,
      );

      await tester.tap(find.text(_l10n.removeAccount).last);
      await tester.pumpAndSettle();

      expect(removed, [northwind]);
    });
  });
}
