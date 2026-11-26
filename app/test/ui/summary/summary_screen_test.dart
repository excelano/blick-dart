// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:blick_desktop/ui/app_root.dart';
import 'package:blick_desktop/ui/compose/composer.dart';
import 'package:blick_desktop/ui/preview/email_preview.dart';
import 'package:blick_desktop/ui/sign_in_screen.dart';
import 'package:blick_desktop/ui/summary/detail_pane.dart';
import 'package:blick_desktop/ui/summary/summary_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'summary_test_support.dart';

/// A demo account whose session has expired for bulk mark-read.
class ExpiringGraph extends DemoGraphApi {
  ExpiringGraph({super.now});

  @override
  Future<Set<String>> batchMarkRead(List<String> ids) =>
      Future.error(const SignInRequired());
}

final _now = DateTime(2026, 11, 24, 10);
final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  Future<AppController> pumpApp(
    WidgetTester tester, {
    double width = 1100,
    GraphApi Function()? graph,
  }) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(MemoryKeyValueStore());
    final session = Session(
      settings: settings,
      tokenStore: MemoryTokenStore(),
      openBrowser: (_) async {},
    );
    final demo = graph == null;
    if (!demo) session.state = SessionState.signedIn;
    final controller = AppController(
      session: session,
      settings: settings,
      l10n: _l10n,
      notifier: QuietNotifier(),
      store: MemoryKeyValueStore(),
      demo: demo,
      now: () => _now,
      makeGraph: graph ?? () => DemoGraphApi(now: () => _now),
    )..start();
    await tester.pumpWidget(BlickApp(home: AppRoot(controller: controller)));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> finish(WidgetTester tester, AppController controller) async {
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
    await tester.pumpWidget(const SizedBox());
  }

  testWidgets('the summary shows the day in its sections', (tester) async {
    final controller = await pumpApp(tester);

    expect(find.text('Portfolio Review — Steering Committee'), findsOneWidget);
    expect(find.text(_l10n.laterToday.toUpperCase()), findsOneWidget);
    expect(find.text(_l10n.chats.toUpperCase()), findsOneWidget);
    expect(find.text(_l10n.email.toUpperCase()), findsOneWidget);
    expect(find.text('Licensing Model Check-in'), findsOneWidget);
    expect(find.text('Steering committee deck (v3)'), findsOneWidget);
    expect(find.text(_l10n.selectMessage), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('an RSVP from the detail pane replaces the needs-reply pill', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    expect(find.text(_l10n.needsReply), findsOneWidget);

    await tester.tap(find.text('Licensing Model Check-in'));
    await tester.pumpAndSettle();
    final pane = find.byType(DetailPane);
    expect(
      find.descendant(of: pane, matching: find.text('1:1 with Marcus Reid')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: pane, matching: find.text(_l10n.rsvpAccept)),
    );
    await tester.pumpAndSettle();

    expect(find.text(_l10n.needsReply), findsNothing);
    expect(
      find.descendant(of: pane, matching: find.text(_l10n.responseAccepted)),
      findsWidgets,
    );

    await finish(tester, controller);
  });

  testWidgets('a bulk mark-read offers an undo for 8 seconds', (tester) async {
    final controller = await pumpApp(tester);
    final visible = controller.inbox!.summary!.emails.length;

    await tester.tap(find.byTooltip(_l10n.bulkActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.bulkMarkReadVisible(visible)));
    await tester.pumpAndSettle();

    expect(controller.inbox!.summary!.emails, isEmpty);
    expect(find.text(_l10n.undo), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.text(_l10n.undo), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('a wide window reads the selected email in the pane', (
    tester,
  ) async {
    final controller = await pumpApp(tester);

    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(DetailPane),
        matching: find.byType(EmailPreview),
      ),
      findsOneWidget,
    );
    expect(find.byType(PreviewScreen), findsNothing);

    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('Escape clears the selection and Ctrl+N composes', (
    tester,
  ) async {
    final controller = await pumpApp(tester);
    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EmailPreview), findsNothing);
    expect(find.text(_l10n.selectMessage), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(Composer), findsOneWidget);

    await finish(tester, controller);
  });

  testWidgets('a narrow window opens the email over the summary', (
    tester,
  ) async {
    final controller = await pumpApp(tester, width: 600);
    expect(find.byType(DetailPane), findsNothing);

    await tester.tap(find.text('Steering committee deck (v3)'));
    await tester.pumpAndSettle();

    expect(find.byType(PreviewScreen), findsOneWidget);
    expect(find.byType(EmailPreview), findsOneWidget);

    await tester.tap(find.byTooltip(_l10n.close));
    await tester.pumpAndSettle();
    expect(find.byType(PreviewScreen), findsNothing);

    await finish(tester, controller);
  });

  testWidgets('SignInRequired from an action returns to sign-in', (
    tester,
  ) async {
    final controller = await pumpApp(
      tester,
      graph: () => ExpiringGraph(now: () => _now),
    );
    expect(find.byType(SummaryScreen), findsOneWidget);
    final visible = controller.inbox!.summary!.emails.length;

    await tester.tap(find.byTooltip(_l10n.bulkActions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.bulkMarkReadVisible(visible)));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_l10n.problemSessionExpired), findsOneWidget);
    expect(controller.inbox, isNull);

    await finish(tester, controller);
  });
}
