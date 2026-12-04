// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';

import 'package:blick_core/blick_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

typedef TimerFactory = Timer Function(Duration delay, void Function() fire);

abstract interface class NotificationPlugin {
  /// False when notifications cannot be shown at all.
  Future<bool> initialize(void Function(String? payload) onTap);
  Future<void> show(int id, String title, String body, String payload);
  Future<void> cancel(int id);
}

class LocalNotificationPlugin implements NotificationPlugin {
  LocalNotificationPlugin({
    required this.appName,
    required this.actionName,
    required this.iconAsset,
  });

  static const _windowsAppUserModelId = 'Excelano.Blick';
  static const _windowsActivationGuid = '498f7a7d-7844-453e-8c84-2aead1ef1646';

  final String appName;
  final String actionName;
  final String iconAsset;
  final _plugin = FlutterLocalNotificationsPlugin();

  @override
  Future<bool> initialize(void Function(String? payload) onTap) async {
    final ready =
        await _plugin.initialize(
          settings: InitializationSettings(
            android: const AndroidInitializationSettings('ic_notification'),
            linux: LinuxInitializationSettings(
              defaultActionName: actionName,
              defaultIcon: AssetsLinuxIcon(iconAsset),
            ),
            windows: WindowsInitializationSettings(
              appName: appName,
              appUserModelId: _windowsAppUserModelId,
              guid: _windowsActivationGuid,
            ),
          ),
          onDidReceiveNotificationResponse: (response) =>
              onTap(response.payload),
        ) ??
        false;
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    return ready;
  }

  @override
  Future<void> show(int id, String title, String body, String payload) =>
      _plugin.show(id: id, title: title, body: body, payload: payload);

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}

/// The core's notifications on the Linux desktop. The notification daemon
/// keeps nothing for later, so a notification due in the future waits on a
/// timer here; scheduling an id again replaces its timer. Replacing or
/// clearing a group withdraws only what has not shown yet. Without a working
/// daemon every call does nothing.
class DesktopNotifier implements Notifier {
  DesktopNotifier(
    this._plugin, {
    DateTime Function()? now,
    TimerFactory? startTimer,
  }) : _now = now ?? DateTime.now,
       _startTimer = startTimer ?? Timer.new;

  final NotificationPlugin _plugin;
  final DateTime Function() _now;
  final TimerFactory _startTimer;
  final Map<int, (LocalNotification, Timer)> _pending = {};
  final Map<int, String> _groups = {};
  bool _enabled = false;

  /// Called with the notification the user clicked.
  void Function(LocalNotification notification)? onTap;

  static const _meetingGroup = 'blick.meeting';
  static const _briefGroup = 'blick.brief';

  Future<void> start() async {
    try {
      _enabled = await _plugin.initialize(_tapped);
    } on Object {
      _enabled = false;
    }
  }

  /// Stable across runs, so a notification shown before a restart is still
  /// the one a later call replaces or cancels.
  static int numericId(String id) {
    var hash = 0x811c9dc5;
    for (final unit in utf8.encode(id)) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }

  @override
  Future<void> scheduleMeetingReminders(
    List<LocalNotification> reminders,
  ) async {
    await _cancelGroup(_meetingGroup);
    for (final reminder in reminders) {
      await _schedule(reminder);
    }
  }

  @override
  Future<void> clearMeetingReminders() => _cancelGroup(_meetingGroup);

  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async {
    for (final nudge in nudges) {
      await _schedule(nudge);
    }
  }

  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async {
    await _cancelGroup(_briefGroup);
    await _schedule(brief);
  }

  @override
  Future<void> cancelDailyBrief() => _cancelGroup(_briefGroup);

  @override
  Future<void> schedule(LocalNotification notification) =>
      _schedule(notification);

  @override
  Future<void> cancel(String id) => _cancel(numericId(id));

  @override
  Future<void> cancelPending(String id) async {
    final numeric = numericId(id);
    if (_pending.remove(numeric) case (_, final timer)) {
      timer.cancel();
      _groups.remove(numeric);
    }
  }

  @override
  Future<void> rearm() async {
    for (final MapEntry(key: id, value: (notification, timer)) in [
      ..._pending.entries,
    ]) {
      timer.cancel();
      _pending.remove(id);
      await _arm(id, notification);
    }
  }

  @override
  Future<void> cancelAll() async {
    for (final id in [..._groups.keys]) {
      await _cancel(id);
    }
  }

  Future<void> _schedule(LocalNotification notification) async {
    if (!_enabled) return;
    final id = numericId(notification.id);
    _pending.remove(id)?.$2.cancel();
    _groups[id] = notification.group;
    await _arm(id, notification);
  }

  /// Waits for [notification]'s time on the wall clock, or shows it now when
  /// that has passed and it has not expired.
  Future<void> _arm(int id, LocalNotification notification) async {
    final now = _now();
    final wait = notification.fireAt?.difference(now);
    if (wait != null && wait > Duration.zero) {
      _pending[id] = (
        notification,
        _startTimer(wait, () {
          _pending.remove(id);
          unawaited(_arm(id, notification));
        }),
      );
      return;
    }
    final expiresAt = notification.expiresAt;
    if (expiresAt != null && !now.isBefore(expiresAt)) {
      _groups.remove(id);
      return;
    }
    await _show(id, notification);
  }

  Future<void> _show(int id, LocalNotification notification) async {
    final subtitle = notification.subtitle;
    try {
      await _plugin.show(
        id,
        notification.title,
        subtitle == null || subtitle.isEmpty
            ? notification.body
            : '$subtitle\n${notification.body}',
        _encode(notification),
      );
    } on Object {
      return;
    }
  }

  Future<void> _cancelGroup(String group) async {
    final ids = [
      for (final MapEntry(key: id, value: (notification, _))
          in _pending.entries)
        if (notification.group == group) id,
    ];
    for (final id in ids) {
      await _cancel(id);
    }
  }

  Future<void> _cancel(int id) async {
    _pending.remove(id)?.$2.cancel();
    _groups.remove(id);
    if (!_enabled) return;
    try {
      await _plugin.cancel(id);
    } on Object {
      return;
    }
  }

  void _tapped(String? payload) {
    final notification = payload == null ? null : _decode(payload);
    if (notification != null) onTap?.call(notification);
  }

  static String _encode(LocalNotification notification) => jsonEncode({
    'id': notification.id,
    'title': notification.title,
    'subtitle': notification.subtitle,
    'body': notification.body,
    'group': notification.group,
    'payload': notification.payload,
  });

  static LocalNotification? _decode(String payload) {
    try {
      final json = jsonDecode(payload) as Map<String, Object?>;
      return LocalNotification(
        id: json['id']! as String,
        title: json['title']! as String,
        subtitle: json['subtitle'] as String?,
        body: json['body']! as String,
        group: json['group']! as String,
        payload: Map<String, String>.from(json['payload']! as Map),
      );
    } on Object {
      return null;
    }
  }
}
