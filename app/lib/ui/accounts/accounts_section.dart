// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/accounts.dart';
import '../../state/session.dart';
import 'add_account_dialog.dart';
import 'session_error_text.dart';

/// The accounts in Blick, each with its sign-in and removal, and a way to
/// add another.
class AccountsSection extends StatelessWidget {
  const AccountsSection({
    super.key,
    required this.accounts,
    required this.onRemove,
  });

  final Accounts accounts;

  /// Removes the account with this id, after the user has confirmed.
  final ValueChanged<String> onRemove;

  Future<void> _confirmRemove(BuildContext context, Session session) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.removeAccountConfirm(session.account.address)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.removeAccount),
          ),
        ],
      ),
    );
    if (confirmed ?? false) onRemove(session.account.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) => Column(
        children: [
          for (final session in accounts.sessions)
            ListenableBuilder(
              listenable: session,
              builder: (context, _) => _AccountTile(
                session: session,
                onRemove: () => unawaited(_confirmRemove(context, session)),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: Text(l10n.addAccount),
            onTap: () => unawaited(showAddAccountDialog(context, accounts)),
          ),
        ],
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.session, required this.onRemove});

  final Session session;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final account = session.account;
    final registration = account.registration;
    final error = session.error;
    return ListTile(
      title: Text(account.address),
      subtitle: registration.isPublished && error == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!registration.isPublished)
                  Text(l10n.registrationCustom(registration.clientId)),
                if (error != null)
                  SessionErrorText(error: error, address: account.address),
              ],
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (session.state != SessionState.signedIn)
            TextButton(
              onPressed: session.state == SessionState.signingIn
                  ? null
                  : session.signIn,
              child: Text(l10n.signIn),
            ),
          IconButton(
            tooltip: l10n.removeAccount,
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
