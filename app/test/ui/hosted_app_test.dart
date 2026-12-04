// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_host.dart';
import 'package:blick_desktop/ui/hosted_app.dart';
import 'package:blick_desktop/ui/settings/settings_screen.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:blick_desktop/ui/summary/summary_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/accounts.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  final now = DateTime(2026, 11, 26, 10);

  Future<AppHost> pumpHosted(WidgetTester tester, {bool demo = false}) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final host = await AppHost.start(
      build: ({required demo}) =>
          buildHostedController(demo: demo, now: () => now),
      clearNotifications: () async {},
      demo: demo,
    );
    await tester.pumpWidget(HostedApp(host: host));
    await tester.pumpAndSettle();
    return host;
  }

  Future<void> finish(WidgetTester tester, AppHost host) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox());
    host.controller.dispose();
  }

  testWidgets('the sample opens from sign-in under its banner, and leaves', (
    tester,
  ) async {
    final host = await pumpHosted(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_l10n.sampleBanner), findsNothing);

    await tester.tap(find.text(_l10n.trySample));
    await tester.pumpAndSettle();
    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.text(_l10n.sampleBanner), findsOneWidget);

    await tester.tap(find.text(_l10n.leaveSample));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_l10n.sampleBanner), findsNothing);
    expect(find.text(_l10n.trySample), findsOneWidget);
    await finish(tester, host);
  });

  testWidgets('the screens under the banner leave the status bar to it, '
      'and take it back when the sample ends', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 120);
    addTearDown(tester.view.resetPadding);
    final host = await pumpHosted(tester);
    double topInset() =>
        MediaQuery.paddingOf(tester.element(find.byType(Scaffold).first)).top;
    expect(topInset(), 120);

    await tester.tap(find.text(_l10n.trySample));
    await tester.pumpAndSettle();
    expect(topInset(), 0);

    await tester.tap(find.text(_l10n.leaveSample));
    await tester.pumpAndSettle();
    expect(topInset(), 120);
    await finish(tester, host);
  });

  testWidgets('leaving the sample closes a screen opened over it', (
    tester,
  ) async {
    final host = await pumpHosted(tester);
    await tester.tap(find.text(_l10n.trySample));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(_l10n.settings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.text(_l10n.leaveSample));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    await finish(tester, host);
  });

  testWidgets('a demo start shows the workday without the banner', (
    tester,
  ) async {
    final host = await pumpHosted(tester, demo: true);
    expect(find.byType(SummaryScreen), findsOneWidget);
    expect(find.text(_l10n.sampleBanner), findsNothing);
    await finish(tester, host);
  });
}
