// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/l10n/app_localizations.dart';
import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/session.dart';
import 'package:blick_desktop/state/settings.dart';
import 'package:blick_desktop/ui/summary/summary_actions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'summary_test_support.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

void main() {
  setUpAll(() => useLocalTimeZone(null));

  late AppController controller;
  late SummaryActions actions;

  setUp(() {
    final settings = Settings(MemoryKeyValueStore());
    controller = AppController(
      session: Session(
        settings: settings,
        tokenStore: MemoryTokenStore(),
        openBrowser: (_) async {},
      ),
      settings: settings,
      l10n: _l10n,
      notifier: QuietNotifier(),
      store: MemoryKeyValueStore(),
      demo: true,
      now: () => testNow,
      makeGraph: () => DemoGraphApi(now: () => testNow),
    )..start();
    actions = SummaryActions(controller);
  });

  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    controller.dispose();
  }

  testWidgets('a link with another scheme is refused with a note', (
    tester,
  ) async {
    await tester.pump();
    actions.openLink(Uri.parse('file:///etc/passwd'));
    expect(controller.inbox!.transientMessage?.text, _l10n.linkNotOpened);
    await finish(tester);
  });

  testWidgets('a malformed join link shows a note instead of throwing', (
    tester,
  ) async {
    await tester.pump();
    actions.join(meetingAt(Duration.zero, joinUrl: 'https://[teams'));
    expect(controller.inbox!.transientMessage?.text, _l10n.linkNotOpened);
    await finish(tester);
  });
}
