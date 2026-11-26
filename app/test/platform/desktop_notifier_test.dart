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

  LocalNotification note(
    String id, {
    String group = 'blick.reminder',
    DateTime? fireAt,
    String title = 'Grace Hopper',
    Map<String, String> payload = const {},
  }) => LocalNotification(
    id: id,
    title: title,
    subtitle: 'Quarterly numbers',
    body: 'Please review.',
    group: group,
    fireAt: fireAt,
    payload: payload,
  );

  Future<DesktopNotifier> started(FakePlugin p) async {
    final n = DesktopNotifier(
      p,
      now: () => now,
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
    plugin = FakePlugin();
    timers = [];
    notifier = await started(plugin);
  });

  test('a notification due now or without a time shows at once', () async {
    await notifier.showNewMessages([note('blick.message.mail.e1')]);
    await notifier.scheduleEmailReminder(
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
    await notifier.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );

    expect(plugin.shown, isEmpty);
    expect(timers.single.delay, const Duration(minutes: 5));
    timers.single.fire();
    await pumpEventQueue();
    expect(
      plugin.shown.single.$1,
      DesktopNotifier.numericId('blick.reminder.e1'),
    );
  });

  test('scheduling the same id again replaces its timer', () async {
    await notifier.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );
    await notifier.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: now.add(const Duration(hours: 2))),
    );

    expect(timers.first.cancelled, isTrue);
    expect(timers.last.cancelled, isFalse);
    expect(timers.last.delay, const Duration(hours: 2));
  });

  test('cancel stops the timer and withdraws the notification', () async {
    await notifier.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );

    await notifier.cancelEmailReminder('blick.reminder.e1');

    expect(timers.single.cancelled, isTrue);
    expect(plugin.cancelled, [DesktopNotifier.numericId('blick.reminder.e1')]);
  });

  test('meeting reminders replace the whole set', () async {
    final later = now.add(const Duration(hours: 1));
    await notifier.scheduleMeetingReminders([
      note('blick.meeting.m1', group: 'blick.meeting', fireAt: later),
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);
    await notifier.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: later),
    );

    await notifier.scheduleMeetingReminders([
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);

    expect([for (final t in timers) t.cancelled], [true, true, false, false]);

    await notifier.clearMeetingReminders();
    expect([for (final t in timers) t.cancelled], [true, true, false, true]);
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
    await quiet.scheduleEmailReminder(
      note('blick.reminder.e1', fireAt: now.add(const Duration(minutes: 5))),
    );
    await quiet.cancelAll();

    expect(dead.shown, isEmpty);
    expect(dead.cancelled, isEmpty);
    expect(timers, isEmpty);
  });
}
