// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/accounts.dart';
import 'session_error_text.dart';

/// Opens the dialog without the error an earlier attempt left.
Future<void> showAddAccountDialog(BuildContext context, Accounts accounts) {
  accounts.clearAddError();
  return showDialog<void>(
    context: context,
    builder: (_) => AddAccountDialog(accounts: accounts),
  );
}

/// Signs in another account, with the published registration or one whose
/// client and tenant ID the user supplies. Closes once the account is added.
class AddAccountDialog extends StatefulWidget {
  const AddAccountDialog({super.key, required this.accounts});

  final Accounts accounts;

  @override
  State<AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<AddAccountDialog> {
  final _clientId = TextEditingController();
  final _tenantId = TextEditingController();

  @override
  void dispose() {
    _clientId.dispose();
    _tenantId.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final accounts = widget.accounts;
    final before = accounts.sessions.length;
    await accounts.add(clientId: _clientId.text, tenantId: _tenantId.text);
    if (!mounted || accounts.sessions.length == before) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accounts = widget.accounts;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: accounts,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.addAccount,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _clientId,
                  enabled: !accounts.adding,
                  decoration: InputDecoration(labelText: l10n.clientIdLabel),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _tenantId,
                  enabled: !accounts.adding,
                  decoration: InputDecoration(labelText: l10n.tenantIdLabel),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.customRegistrationHelp,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (accounts.adding) ...[
                  const SizedBox(height: 12),
                  Text(l10n.waitingForBrowser),
                ],
                if (accounts.addError case final error?) ...[
                  const SizedBox(height: 12),
                  SessionErrorText(error: error),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: accounts.adding
                            ? accounts.cancelAdd
                            : () => Navigator.of(context).pop(),
                        child: Text(l10n.cancel),
                      ),
                      FilledButton(
                        onPressed: accounts.adding ? null : _signIn,
                        child: Text(l10n.signIn),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
