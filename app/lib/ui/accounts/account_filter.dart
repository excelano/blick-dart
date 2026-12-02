// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/accounts.dart';
import '../../state/session.dart';

/// Picks all accounts or the one account the window shows, by short name; a
/// signed-out account carries a warning. Nothing to pick with one account,
/// so nothing shows.
class AccountFilter extends StatelessWidget {
  const AccountFilter({super.key, required this.accounts});

  final Accounts accounts;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: accounts,
    builder: (context, _) {
      final sessions = accounts.sessions;
      if (sessions.length < 2) return const SizedBox.shrink();
      return ListenableBuilder(
        listenable: Listenable.merge(sessions),
        builder: (context, _) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: DropdownButton<String>(
            value: accounts.viewingAll
                ? AccountList.allAccountsView
                : accounts.viewed?.account.id,
            underline: const SizedBox.shrink(),
            onChanged: (id) {
              if (id == AccountList.allAccountsView) {
                unawaited(accounts.viewAll());
              } else if (id != null) {
                unawaited(accounts.view(id));
              }
            },
            items: [
              DropdownMenuItem(
                value: AccountList.allAccountsView,
                child: Text(AppLocalizations.of(context).allAccounts),
              ),
              for (final session in sessions)
                DropdownMenuItem(
                  value: session.account.id,
                  child: _AccountLabel(
                    label: accounts.labelFor(session.account.id) ?? '',
                    signedOut: session.state != SessionState.signedIn,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _AccountLabel extends StatelessWidget {
  const _AccountLabel({required this.label, required this.signedOut});

  final String label;
  final bool signedOut;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label),
      if (signedOut) ...[
        const SizedBox(width: 6),
        Icon(
          Icons.warning_amber,
          size: 18,
          color: Theme.of(context).colorScheme.error,
          semanticLabel: AppLocalizations.of(context).accountSignedOut,
        ),
      ],
    ],
  );
}
