// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../inbox/notifier.dart';

/// Scopes one account's notifications on a [Notifier] shared by all accounts:
/// ids, payload and title carry the account, so one account's replace, cancel
/// and sign-out never touch another's.
class AccountNotifier implements Notifier {
  AccountNotifier(
    this._inner, {
    required String accountId,
    required String? Function() label,
  }) : _accountId = accountId,
       _label = label;

  final Notifier _inner;
  final String _accountId;
  final String? Function() _label;
  final Set<String> _scheduledIds = {};
  Set<String> _meetingIds = {};

  String _scopedId(String id) => '$id@$_accountId';

  LocalNotification _scoped(LocalNotification n) {
    final label = _label();
    return LocalNotification(
      id: _scopedId(n.id),
      title: label == null ? n.title : '$label: ${n.title}',
      subtitle: n.subtitle,
      body: n.body,
      group: n.group,
      fireAt: n.fireAt,
      expiresAt: n.expiresAt,
      payload: {...n.payload, 'account': _accountId},
    );
  }

  @override
  Future<void> scheduleMeetingReminders(
    List<LocalNotification> reminders,
  ) async {
    await _cancelMeetingReminders();
    for (final reminder in reminders) {
      _meetingIds.add(_scopedId(reminder.id));
      await schedule(reminder);
    }
  }

  @override
  Future<void> clearMeetingReminders() => _cancelMeetingReminders();

  Future<void> _cancelMeetingReminders() async {
    final ids = _meetingIds;
    _meetingIds = {};
    for (final id in ids) {
      _scheduledIds.remove(id);
      await _inner.cancelPending(id);
    }
  }

  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) {
    final scoped = nudges.map(_scoped).toList();
    _scheduledIds.addAll(scoped.map((n) => n.id));
    return _inner.showNewMessages(scoped);
  }

  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) =>
      _inner.scheduleDailyBrief(brief);

  @override
  Future<void> cancelDailyBrief() => _inner.cancelDailyBrief();

  @override
  Future<void> schedule(LocalNotification notification) async {
    final scoped = _scoped(notification);
    _scheduledIds.add(scoped.id);
    await _inner.schedule(scoped);
  }

  @override
  Future<void> cancel(String id) {
    final scopedId = _scopedId(id);
    _scheduledIds.remove(scopedId);
    return _inner.cancel(scopedId);
  }

  @override
  Future<void> cancelPending(String id) {
    final scopedId = _scopedId(id);
    _scheduledIds.remove(scopedId);
    return _inner.cancelPending(scopedId);
  }

  @override
  Future<void> rearm() => _inner.rearm();

  @override
  Future<void> cancelAll() async {
    final ids = _scheduledIds.toList();
    _scheduledIds.clear();
    _meetingIds.clear();
    for (final id in ids) {
      await _inner.cancel(id);
    }
  }
}
