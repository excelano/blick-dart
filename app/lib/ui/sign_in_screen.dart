// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../state/session.dart';
import '../state/settings.dart';
import 'registration_section.dart';

class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.session,
    required this.settings,
  });

  final Session session;
  final Settings settings;

  void _openRegistration(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: settings,
            builder: (_, _) => RegistrationSection(
              settings: settings,
              session: session,
              onDone: () => Navigator.of(dialog).pop(),
            ),
          ),
        ),
      ),
    ),
  );

  String _message(AppLocalizations l10n, SessionProblem problem) =>
      switch (problem) {
        SessionProblem.timedOut => l10n.problemTimedOut,
        SessionProblem.accessDenied => l10n.problemAccessDenied,
        SessionProblem.sessionExpired => l10n.problemSessionExpired,
        SessionProblem.redirectNotRegistered =>
          l10n.problemRedirectNotRegistered,
        SessionProblem.applicationNotFound => l10n.problemApplicationNotFound,
        SessionProblem.network => l10n.problemNetwork,
        SessionProblem.browserUnavailable => l10n.problemBrowserUnavailable,
        SessionProblem.storage => l10n.problemStorage,
        SessionProblem.other => l10n.problemOther,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings),
            onPressed: () => _openRegistration(context),
          ),
        ],
      ),
      body: Center(
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final signingIn = session.state == SessionState.signingIn;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(appName, style: theme.textTheme.displayMedium),
                const SizedBox(height: 8),
                Text(l10n.appTagline, style: theme.textTheme.titleMedium),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: signingIn ? null : session.signIn,
                  child: Text(l10n.signInWithMicrosoft),
                ),
                if (signingIn) ...[
                  const SizedBox(height: 12),
                  Text(l10n.waitingForBrowser),
                  TextButton(
                    onPressed: session.cancelSignIn,
                    child: Text(l10n.cancel),
                  ),
                ],
                if (session.error case final error?) ...[
                  const SizedBox(height: 12),
                  Text(
                    _message(l10n, error.problem),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                  if (error.detail case final detail?)
                    Text(detail, style: theme.textTheme.bodySmall),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
