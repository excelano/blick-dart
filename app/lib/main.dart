// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'l10n/app_localizations.dart';
import 'platform/browser.dart';
import 'platform/prefs_store.dart';
import 'platform/secure_token_store.dart';
import 'state/session.dart';
import 'state/settings.dart';
import 'ui/sign_in_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = Settings(await PrefsStore.load());
  final session = Session(
    settings: settings,
    tokenStore: const SecureTokenStore(),
    openBrowser: openBrowser,
  );
  await session.restore();
  runApp(
    BlickApp(
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.state == SessionState.signedIn
            ? _SignedInPlaceholder(session: session)
            : SignInScreen(session: session, settings: settings),
      ),
    ),
  );
}

class _SignedInPlaceholder extends StatelessWidget {
  const _SignedInPlaceholder({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.signedIn),
            TextButton(onPressed: session.signOut, child: Text(l10n.signOut)),
          ],
        ),
      ),
    );
  }
}
