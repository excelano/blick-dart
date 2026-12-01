// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../state/accounts.dart';
import '../state/session.dart';
import 'accounts/account_filter.dart';
import 'accounts/add_account_dialog.dart';

/// Signs in the first account, or with [session] given, signs that account
/// in again.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key, required this.accounts, this.session});

  final Accounts accounts;
  final Session? session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = this.session;
    return Scaffold(
      appBar: AppBar(
        title: session == null ? null : AccountFilter(accounts: accounts),
        actions: [
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings),
            onPressed: () => showAddAccountDialog(context, accounts),
          ),
        ],
      ),
      body: Center(
        child: ListenableBuilder(
          listenable: session ?? accounts,
          builder: (context, _) {
            final signingIn = session == null
                ? accounts.adding
                : session.state == SessionState.signingIn;
            final error = session == null ? accounts.addError : session.error;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(appName, style: theme.textTheme.displayMedium),
                const SizedBox(height: 8),
                Text(
                  session?.account.address ?? l10n.appTagline,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: signingIn
                      ? null
                      : session?.signIn ?? () => accounts.add(),
                  child: Text(l10n.signInWithMicrosoft),
                ),
                if (signingIn) ...[
                  const SizedBox(height: 12),
                  Text(l10n.waitingForBrowser),
                  TextButton(
                    onPressed: session?.cancelSignIn ?? accounts.cancelAdd,
                    child: Text(l10n.cancel),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  SessionErrorText(
                    error: error,
                    address: session?.account.address,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// What went wrong signing in, and Microsoft's own words when Blick has no
/// better ones. [address] is the account the sign-in was for.
class SessionErrorText extends StatelessWidget {
  const SessionErrorText({super.key, required this.error, this.address});

  final SessionError error;
  final String? address;

  String _message(AppLocalizations l10n) => switch (error.problem) {
    SessionProblem.timedOut => l10n.problemTimedOut,
    SessionProblem.accessDenied => l10n.problemAccessDenied,
    SessionProblem.sessionExpired => l10n.problemSessionExpired,
    SessionProblem.redirectNotRegistered => l10n.problemRedirectNotRegistered,
    SessionProblem.applicationNotFound => l10n.problemApplicationNotFound,
    SessionProblem.network => l10n.problemNetwork,
    SessionProblem.browserUnavailable => l10n.problemBrowserUnavailable,
    SessionProblem.storage => l10n.problemStorage,
    SessionProblem.wrongAccount => switch (address) {
      final address? => l10n.problemWrongAccount(address),
      null => l10n.problemOther,
    },
    SessionProblem.alreadyAdded => l10n.problemAlreadyAdded,
    SessionProblem.noIdentity => l10n.problemNoIdentity,
    SessionProblem.other => l10n.problemOther,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _message(AppLocalizations.of(context)),
          style: TextStyle(color: theme.colorScheme.error),
        ),
        if (error.detail case final detail?)
          Text(detail, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
