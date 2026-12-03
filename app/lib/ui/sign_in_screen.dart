// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../state/accounts.dart';
import '../state/session.dart';
import 'accounts/account_filter.dart';
import 'accounts/add_account_dialog.dart';
import 'accounts/remove_account_dialog.dart';
import 'accounts/session_error_text.dart';

/// Signs in the first account, or with [session] given, signs that account
/// in again or removes it.
class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.accounts,
    required this.onRemove,
    this.session,
    this.onTrySample,
  });

  final Accounts accounts;
  final Session? session;

  /// Removes the account with this id, after the user has confirmed.
  final ValueChanged<String> onRemove;

  final VoidCallback? onTrySample;

  Future<void> _confirmRemove(BuildContext context, Account account) async {
    if (await confirmRemoveAccount(context, account.address)) {
      onRemove(account.id);
    }
  }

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
            tooltip: l10n.addAccount,
            icon: const Icon(Icons.person_add_alt),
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
                ] else if (session != null)
                  TextButton(
                    onPressed: () =>
                        unawaited(_confirmRemove(context, session.account)),
                    child: Text(l10n.removeAccount),
                  )
                else if (onTrySample case final trySample?) ...[
                  const SizedBox(height: 12),
                  TextButton(onPressed: trySample, child: Text(l10n.trySample)),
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
