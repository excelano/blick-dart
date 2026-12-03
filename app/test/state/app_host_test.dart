// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_desktop/state/app_controller.dart';
import 'package:blick_desktop/state/app_host.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/accounts.dart';

void main() {
  late List<AppController> built;
  late int cleared;

  Future<AppController> build({required bool demo}) async {
    final controller = await buildHostedController(demo: demo);
    built.add(controller);
    return controller;
  }

  setUp(() {
    built = [];
    cleared = 0;
  });

  Future<AppHost> startHost({bool demo = false}) => AppHost.start(
    build: build,
    clearNotifications: () async => cleared++,
    demo: demo,
  );

  test('starts the controller it is asked for, not in the sample', () async {
    final host = await startHost();
    expect(host.controller.demo, isFalse);
    expect(host.inSample, isFalse);
    expect(built, hasLength(1));
  });

  test('trying the sample swaps in a demo controller', () async {
    final host = await startHost();
    void quit() {}
    host.controller.onQuit = quit;
    final real = host.controller;
    var notified = 0;
    host.addListener(() => notified++);

    await host.trySample();
    expect(host.controller, isNot(same(real)));
    expect(host.controller.demo, isTrue);
    expect(host.controller.workday, isNotNull);
    expect(host.controller.onQuit, same(quit));
    expect(host.inSample, isTrue);
    expect(cleared, 1);
    expect(notified, 1);
  });

  test('leaving the sample swaps a fresh real controller back in', () async {
    final host = await startHost();
    await host.trySample();
    final sample = host.controller;

    await host.leaveSample();
    expect(host.controller, isNot(same(sample)));
    expect(host.controller.demo, isFalse);
    expect(host.inSample, isFalse);
    expect(cleared, 2);
    expect(built, hasLength(3));
  });

  test('a demo start is not a sample the user can leave', () async {
    final host = await startHost(demo: true);
    expect(host.controller.demo, isTrue);
    expect(host.inSample, isFalse);
  });

  test('trying the sample twice builds it once', () async {
    final host = await startHost();
    await host.trySample();
    await host.trySample();
    expect(built, hasLength(2));
  });
}
