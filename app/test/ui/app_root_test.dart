// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:blick_desktop/ui/app_root.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'summary/summary_test_support.dart';

void main() {
  setUpAll(() => useLocalTimeZone(null));

  Future<AppController> pumpRoot(
    WidgetTester tester, {
    required bool demo,
  }) async {
    final now = DateTime(2026, 11, 26, 10);
    final settings = Settings(MemoryKeyValueStore());
    final controller = AppController(
      session: Session(
        settings: settings,
        tokenStore: MemoryTokenStore(),
        openBrowser: (_) async {},
      ),
      settings: settings,
      l10n: lookupAppLocalizations(const Locale('en')),
      notifier: QuietNotifier(),
      store: MemoryKeyValueStore(),
      demo: demo,
      now: () => now,
      makeGraph: () => DemoGraphApi(now: () => now),
    )..start();
    await tester.pumpWidget(BlickApp(home: AppRoot(controller: controller)));
    await tester.pumpAndSettle();
    return controller;
  }

  for (final demo in [false, true]) {
    testWidgets(
      'Ctrl+Q quits from the ${demo ? 'summary' : 'sign-in screen'}',
      (tester) async {
        final controller = await pumpRoot(tester, demo: demo);
        expect(find.byType(SignInScreen), demo ? findsNothing : findsOneWidget);
        var quits = 0;
        controller.onQuit = () => quits++;

        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);

        expect(quits, 1);
        await tester.pump(const Duration(seconds: 10));
        controller.dispose();
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
