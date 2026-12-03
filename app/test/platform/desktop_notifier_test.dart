// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/desktop_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePlugin implements NotificationPlugin {
  FakePlugin({this.works = true});

  final bool works;
  final List<(int, String, String)> shown = [];
  final List<int> cancelled = [];
  void Function(String? payload)? onTap;
  String? lastPayload;

  @override
  Future<bool> initialize(void Function(String? payload) onTap) async {
    if (!works) throw StateError('no notification daemon');
    this.onTap = onTap;
    return true;
  }

  @override
  Future<void> show(int id, String title, String body, String payload) async {
    shown.add((id, title, body));
    lastPayload = payload;
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

class FakeTimer implements Timer {
  FakeTimer(this.delay, this.fire);

  final Duration delay;
  final void Function() fire;
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}

void main() {
  final now = DateTime.utc(2026, 11, 26, 15);
  late FakePlugin plugin;
  late List<FakeTimer> timers;
  late DesktopNotifier notifier;
  late DateTime clock;

  LocalNotification note(
    String id, {
    String group = 'blick.reminder',
    DateTime? fireAt,
    DateTime? expiresAt,
    String title = 'Grace Hopper',
    Map<String, String> payload = const {},
  }) => LocalNotification(
    id: id,
    title: title,
    subtitle: 'Quarterly numbers',
    body: 'Please review.',
    group: group,
    fireAt: fireAt,
    expiresAt: expiresAt,
    payload: payload,
  );

  Future<DesktopNotifier> started(FakePlugin p) async {
    final n = DesktopNotifier(
      p,
      now: () => clock,
      startTimer: (delay, fire) {
        final timer = FakeTimer(delay, fire);
        timers.add(timer);
        return timer;
      },
    );
    await n.start();
    return n;
  }

  setUp(() async {
    clock = now;
    plugin = FakePlugin();
    timers = [];
    notifier = await started(plugin);
  });

  test('a notification due now or without a time shows at once', () async {
    await notifier.showNewMessages([note('blick.message.mail.e1')]);
    await notifier.schedule(
      note('blick.reminder.e2', fireAt: now.subtract(const Duration(hours: 1))),
    );

    expect(timers, isEmpty);
    expect(plugin.shown, [
      (
        DesktopNotifier.numericId('blick.message.mail.e1'),
        'Grace Hopper',
        'Quarterly numbers\nPlease review.',
      ),
      (
        DesktopNotifier.numericId('blick.reminder.e2'),
        'Grace Hopper',
        'Quarterly numbers\nPlease review.',
      ),
    ]);
  });

  test('a future notification waits on a timer and then shows', () async {
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );

    expect(plugin.shown, isEmpty);
    expect(timers.single.delay, const Duration(minutes: 5));
    clock = now.add(const Duration(minutes: 5));
    timers.single.fire();
    await pumpEventQueue();
    expect(
      plugin.shown.single.$1,
      DesktopNotifier.numericId('blick.reminder.e1'),
    );
  });

  test('scheduling the same id again replaces its timer', () async {
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(hours: 2))),
    );

    expect(timers.first.cancelled, isTrue);
    expect(timers.last.cancelled, isFalse);
    expect(timers.last.delay, const Duration(hours: 2));
  });

  test('cancel stops the timer and withdraws the notification', () async {
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );

    await notifier.cancel('blick.reminder.e1');

    expect(timers.single.cancelled, isTrue);
    expect(plugin.cancelled, [DesktopNotifier.numericId('blick.reminder.e1')]);
  });

  test('cancelPending stops the timer and leaves a shown one', () async {
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );
    await notifier.schedule(note('blick.reminder.e2'));

    await notifier.cancelPending('blick.reminder.e1');
    await notifier.cancelPending('blick.reminder.e2');

    expect(timers.single.cancelled, isTrue);
    expect(plugin.cancelled, isEmpty);
  });

  test('meeting reminders replace the whole set', () async {
    final later = now.add(const Duration(hours: 1));
    await notifier.scheduleMeetingReminders([
      note('blick.meeting.m1', group: 'blick.meeting', fireAt: later),
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);
    await notifier.schedule(note('blick.reminder.e1', fireAt: later));

    await notifier.scheduleMeetingReminders([
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);

    expect([for (final t in timers) t.cancelled], [true, true, false, false]);

    await notifier.clearMeetingReminders();
    expect([for (final t in timers) t.cancelled], [true, true, false, true]);
  });

  test('rearm times pending notifications again from the wall clock', () async {
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 25))),
    );

    clock = now.add(const Duration(minutes: 17));
    await notifier.rearm();

    expect(timers.first.cancelled, isTrue);
    expect(timers.last.cancelled, isFalse);
    expect(timers.last.delay, const Duration(minutes: 8));
    expect(plugin.shown, isEmpty);
  });

  test('rearm shows what fell due while it is still relevant', () async {
    await notifier.scheduleMeetingReminders([
      note(
        'blick.meeting.m1',
        group: 'blick.meeting',
        fireAt: now.add(const Duration(minutes: 5)),
        expiresAt: now.add(const Duration(minutes: 6)),
      ),
      note(
        'blick.meeting.m2',
        group: 'blick.meeting',
        fireAt: now.add(const Duration(minutes: 2)),
        expiresAt: now.add(const Duration(minutes: 3)),
      ),
    ]);
    await notifier.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 4))),
    );

    clock = now.add(const Duration(minutes: 5, seconds: 30));
    await notifier.rearm();

    expect(
      [for (final s in plugin.shown) s.$1],
      [
        DesktopNotifier.numericId('blick.meeting.m1'),
        DesktopNotifier.numericId('blick.reminder.e1'),
      ],
    );
    expect(timers.where((t) => !t.cancelled), isEmpty);
  });

  test('a timer that fires late drops an expired notification', () async {
    await notifier.scheduleMeetingReminders([
      note(
        'blick.meeting.m1',
        group: 'blick.meeting',
        fireAt: now.add(const Duration(minutes: 1)),
        expiresAt: now.add(const Duration(minutes: 2)),
      ),
    ]);

    clock = now.add(const Duration(minutes: 20));
    timers.single.fire();
    await pumpEventQueue();

    expect(plugin.shown, isEmpty);
  });

  test('replacing reminders leaves one already on screen', () async {
    await notifier.scheduleMeetingReminders([
      note(
        'blick.meeting.m1',
        group: 'blick.meeting',
        fireAt: now.add(const Duration(minutes: 1)),
      ),
    ]);
    clock = now.add(const Duration(minutes: 1));
    timers.single.fire();
    await pumpEventQueue();

    await notifier.scheduleMeetingReminders([]);
    await notifier.cancelDailyBrief();
    expect(plugin.cancelled, isEmpty);

    await notifier.cancelAll();
    expect(plugin.cancelled, [DesktopNotifier.numericId('blick.meeting.m1')]);
  });

  test('a click hands back the notification with its payload', () async {
    LocalNotification? tapped;
    notifier.onTap = (notification) => tapped = notification;
    await notifier.showNewMessages([
      note(
        'blick.meeting.m1',
        group: 'blick.meeting',
        payload: {'joinUrl': 'https://teams.example/join'},
      ),
    ]);

    plugin.onTap!(plugin.lastPayload);

    expect(tapped?.id, 'blick.meeting.m1');
    expect(tapped?.group, 'blick.meeting');
    expect(tapped?.payload, {'joinUrl': 'https://teams.example/join'});
  });

  test('without a notification daemon nothing happens', () async {
    final dead = FakePlugin(works: false);
    final quiet = await started(dead);

    await quiet.showNewMessages([note('blick.message.mail.e1')]);
    await quiet.schedule(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );
    await quiet.cancelAll();

    expect(dead.shown, isEmpty);
    expect(dead.cancelled, isEmpty);
    expect(timers, isEmpty);
  });
}
