// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

import '../inbox/support.dart';

LocalNotification notification(String id, {String title = 'Standup'}) =>
    LocalNotification(
      id: id,
      title: title,
      body: 'body',
      group: 'blick.meeting',
      payload: {'joinUrl': 'https://join'},
    );

void main() {
  late FakeNotifier inner;
  late AccountNotifier a;
  late AccountNotifier b;

  setUp(() {
    inner = FakeNotifier();
    a = AccountNotifier(inner, accountId: 'A', label: () => 'contoso');
    b = AccountNotifier(inner, accountId: 'B', label: () => null);
  });

  test('ids, payload and title carry the account', () async {
    await a.schedule(notification('blick.reminder.e1'));

    final scheduled = inner.scheduled['blick.reminder.e1@A']!;
    expect(scheduled.title, 'contoso: Standup');
    expect(scheduled.payload, {'joinUrl': 'https://join', 'account': 'A'});
  });

  test('no label leaves the title alone', () async {
    await b.schedule(notification('blick.reminder.e1'));

    expect(inner.scheduled['blick.reminder.e1@B']!.title, 'Standup');
  });

  test('meeting reminders replace only this account\'s', () async {
    await a.scheduleMeetingReminders([notification('m1'), notification('m2')]);
    await b.scheduleMeetingReminders([notification('m1')]);
    await a.scheduleMeetingReminders([notification('m3')]);

    expect(inner.scheduled.keys, unorderedEquals(['m3@A', 'm1@B']));
  });

  test('replacing meeting reminders leaves the shown ones alone', () async {
    await a.scheduleMeetingReminders([notification('m1')]);
    await a.scheduleMeetingReminders([notification('m2')]);
    await a.clearMeetingReminders();

    expect(inner.cancelledIds, isEmpty);
    expect(inner.cancelledPendingIds, ['m1@A', 'm2@A']);
  });

  test('cancelPending maps the inbox id to the scheduled id', () async {
    await a.schedule(notification('blick.reminder.e1'));
    await a.cancelPending('blick.reminder.e1');

    expect(inner.cancelledPendingIds, ['blick.reminder.e1@A']);
  });

  test('clearMeetingReminders cancels this account\'s meetings', () async {
    await a.scheduleMeetingReminders([notification('m1')]);
    await b.scheduleMeetingReminders([notification('m1')]);
    await a.clearMeetingReminders();

    expect(inner.scheduled.keys, ['m1@B']);
  });

  test('cancelAll cancels only this account\'s notifications', () async {
    await a.scheduleMeetingReminders([notification('m1')]);
    await a.schedule(notification('blick.reminder.e1'));
    await b.schedule(notification('blick.reminder.e1'));
    await a.cancelAll();

    expect(inner.scheduled.keys, ['blick.reminder.e1@B']);
  });

  test('cancelAll withdraws this account\'s shown nudges only', () async {
    await a.showNewMessages([notification('n1')]);
    await b.showNewMessages([notification('n1')]);
    await a.cancelAll();

    expect(inner.cancelledIds, ['n1@A']);
  });

  test('cancel maps the inbox id to the scheduled id', () async {
    await a.schedule(notification('blick.reminder.e1'));
    await a.cancel('blick.reminder.e1');

    expect(inner.scheduled, isEmpty);
  });

  test('the daily brief and rearm forward to the inner', () async {
    await a.scheduleDailyBrief(notification('blick.brief'));
    expect(inner.brief!.id, 'blick.brief');
    await a.cancelDailyBrief();
    expect(inner.brief, isNull);
    await a.rearm();
    expect(inner.rearmCount, 1);
  });
}
