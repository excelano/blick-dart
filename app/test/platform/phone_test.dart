// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/phone.dart';
import 'package:blick_desktop/state/app_host.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/accounts.dart';

const _toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _toForeground = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void _step(WidgetTester tester, List<AppLifecycleState> states) {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  testWidgets('untilResumed completes at once in front', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var done = false;
    untilResumed().then((_) => done = true);
    await tester.pump();
    expect(done, isTrue);
  });

  testWidgets('untilResumed waits for the app to come back', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    _step(tester, _toBackground);
    var done = false;
    untilResumed().then((_) => done = true);
    await tester.pump();
    expect(done, isFalse);
    _step(tester, _toForeground);
    await tester.pump();
    expect(done, isTrue);
  });

  testWidgets('visibility follows the app being shown and hidden', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final events = <bool>[];
    final listener = followVisibility(events.add);
    addTearDown(listener.dispose);
    _step(tester, [..._toBackground, ..._toForeground]);
    expect(events, [false, true]);
  });

  test('permission is asked each time notifications become wanted', () {
    var asked = 0;
    final asker = PermissionAsker(() async => asked++);
    asker.update(wanted: false);
    expect(asked, 0);
    asker.update(wanted: true);
    asker.update(wanted: true);
    expect(asked, 1);
    asker.update(wanted: false);
    asker.update(wanted: true);
    expect(asked, 2);
  });

  test('the sample never asks for permissions', () async {
    final host = await AppHost.start(
      build: ({required demo}) => buildHostedController(demo: demo),
      clearNotifications: () async {},
      demo: false,
    );
    final asked = <String>[];
    askForPermissions(
      host,
      notifications: () async => asked.add('notifications'),
      exactAlarms: () async => asked.add('alarms'),
    );
    await host.trySample();
    host.controller.settings.meetingReminders = true;
    host.controller.settings.newEmailNudge = NudgeScope.everyone;
    expect(asked, isEmpty);
    host.controller.dispose();
  });
}
