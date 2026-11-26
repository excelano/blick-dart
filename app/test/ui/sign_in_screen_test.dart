// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:blick_desktop/ui/registration_section.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Session session;

  Future<void> pumpScreen(WidgetTester tester) {
    final settings = Settings(MemoryKeyValueStore());
    session = Session(
      settings: settings,
      tokenStore: MemoryTokenStore(),
      openBrowser: (_) async {},
    );
    return tester.pumpWidget(
      BlickApp(
        home: SignInScreen(session: session, settings: settings),
      ),
    );
  }

  testWidgets('shows the name, tagline and sign-in button', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Blick'), findsOneWidget);
    expect(find.text('Your workday at a glance.'), findsOneWidget);
    expect(find.text('Sign in with Microsoft'), findsOneWidget);
  });

  testWidgets('the gear opens the registration dialog', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(RegistrationSection), findsOneWidget);
    expect(find.text('Using the published registration.'), findsOneWidget);
    expect(find.text('Save and sign in'), findsOneWidget);
  });

  testWidgets('an error shows', (tester) async {
    await pumpScreen(tester);
    session.signInRequired();
    await tester.pump();
    expect(find.text('Your session has ended. Sign in again.'), findsOneWidget);
  });
}
