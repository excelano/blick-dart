// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/platform/android_notifier.dart';
import 'package:blick_desktop/platform/notification_codec.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAlarms implements AlarmNotificationPlugin {
  final Map<int, ({String payload, DateTime at})> pending = {};
  final List<({int id, String title, String body, String group})> shown = [];
  final List<int> cancelled = [];
  void Function(String? payload)? onTap;
  String? launchedBy;

  @override
  Future<String?> launchPayload() async => launchedBy;

  @override
  Future<bool> initialize(void Function(String? payload) onTap) async {
    this.onTap = onTap;
    return true;
  }

  @override
  Future<void> show(
    int id,
    String title,
    String body,
    String payload,
    String group,
  ) async => shown.add((id: id, title: title, body: body, group: group));

  @override
  Future<void> scheduleAt(
    int id,
    String title,
    String body,
    String payload,
    String group,
    DateTime at,
  ) async => pending[id] = (payload: payload, at: at);

  @override
  Future<List<({int id, String? payload})>> pendingRequests() async => [
    for (final MapEntry(:key, :value) in pending.entries)
      (id: key, payload: value.payload),
  ];

  @override
  Future<void> cancel(int id) async {
    pending.remove(id);
    cancelled.add(id);
  }

  @override
  Future<void> cancelAll() async {
    pending.clear();
    shown.clear();
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 4, 15);
  late FakeAlarms alarms;
  late AndroidNotifier notifier;

  LocalNotification note(
    String id, {
    String group = 'blick.reminder',
    DateTime? fireAt,
    DateTime? expiresAt,
  }) => LocalNotification(
    id: id,
    title: 'Grace Hopper',
    subtitle: 'Quarterly numbers',
    body: 'Please review.',
    group: group,
    fireAt: fireAt,
    expiresAt: expiresAt,
  );

  setUp(() async {
    alarms = FakeAlarms();
    notifier = AndroidNotifier(alarms, now: () => now);
    await notifier.start();
  });

  test('a notification due now shows at once in its group', () async {
    await notifier.showNewMessages([
      note('blick.message.mail.e1', group: 'blick.mail'),
    ]);
    expect(alarms.shown.single.id, notificationId('blick.message.mail.e1'));
    expect(alarms.shown.single.body, 'Quarterly numbers\nPlease review.');
    expect(alarms.shown.single.group, 'blick.mail');
    expect(alarms.pending, isEmpty);
  });

  test('a future notification is left to an alarm', () async {
    final at = now.add(const Duration(hours: 1));
    await notifier.schedule(note('blick.reminder.e1', fireAt: at));
    expect(alarms.shown, isEmpty);
    expect(alarms.pending[notificationId('blick.reminder.e1')]?.at, at);
  });

  test('a notification past its expiry is dropped', () async {
    await notifier.schedule(
      note(
        'blick.meeting.m1',
        group: 'blick.meeting',
        fireAt: now.subtract(const Duration(minutes: 5)),
        expiresAt: now.subtract(const Duration(minutes: 1)),
      ),
    );
    expect(alarms.shown, isEmpty);
    expect(alarms.pending, isEmpty);
  });

  test('meeting reminders replace every pending meeting alarm, '
      'even from an earlier run, and leave other groups', () async {
    final later = now.add(const Duration(hours: 1));
    await notifier.schedule(note('blick.reminder.e1', fireAt: later));
    final earlierRun = AndroidNotifier(alarms, now: () => now);
    await earlierRun.start();
    await earlierRun.scheduleMeetingReminders([
      note('blick.meeting.m1', group: 'blick.meeting', fireAt: later),
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);
    await notifier.scheduleMeetingReminders([
      note('blick.meeting.m2', group: 'blick.meeting', fireAt: later),
    ]);
    expect(
      alarms.pending.keys,
      unorderedEquals([
        notificationId('blick.reminder.e1'),
        notificationId('blick.meeting.m2'),
      ]),
    );
  });

  test('the brief replaces the pending brief and can be cancelled', () async {
    final at = now.add(const Duration(hours: 16));
    await notifier.scheduleDailyBrief(
      note('blick.brief.a', group: 'blick.brief', fireAt: at),
    );
    await notifier.scheduleDailyBrief(
      note('blick.brief.b', group: 'blick.brief', fireAt: at),
    );
    expect(alarms.pending.keys, [notificationId('blick.brief.b')]);
    await notifier.cancelDailyBrief();
    expect(alarms.pending, isEmpty);
  });

  test('cancelPending leaves a notification that already showed', () async {
    await notifier.schedule(note('blick.reminder.e1'));
    await notifier.cancelPending('blick.reminder.e1');
    expect(alarms.cancelled, isEmpty);
    await notifier.schedule(
      note('blick.reminder.e2', fireAt: now.add(const Duration(hours: 1))),
    );
    await notifier.cancelPending('blick.reminder.e2');
    expect(alarms.cancelled, [notificationId('blick.reminder.e2')]);
  });

  test('a tap hands back the notification with its payload', () async {
    LocalNotification? tapped;
    notifier.onTap = (notification) => tapped = notification;
    alarms.onTap!(
      encodeNotification(note('blick.meeting.m1', group: 'blick.meeting')),
    );
    expect(tapped?.id, 'blick.meeting.m1');
    expect(tapped?.group, 'blick.meeting');
  });

  test('the tap that launched the app reaches the first onTap', () async {
    alarms = FakeAlarms()
      ..launchedBy = encodeNotification(note('blick.reminder.e1'));
    notifier = AndroidNotifier(alarms, now: () => now);
    await notifier.start();
    final tapped = <String>[];
    notifier.onTap = (notification) => tapped.add(notification.id);
    notifier.onTap = (notification) => tapped.add('again ${notification.id}');
    expect(tapped, ['blick.reminder.e1']);
  });
}
