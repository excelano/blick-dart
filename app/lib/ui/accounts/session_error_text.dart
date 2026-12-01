// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/session.dart';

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
