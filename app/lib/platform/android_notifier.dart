// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/app_localizations.dart';
import 'notification_codec.dart';
import 'platform_notifier.dart';

Map<String, String> notificationChannelNames(AppLocalizations l10n) => {
  'blick.meeting': l10n.meetingReminders,
  'blick.mail': l10n.newEmailNudge,
  'blick.chat': l10n.newChatNudge,
  'blick.brief': l10n.morningBrief,
  'blick.reminder': l10n.emailReminders,
};

abstract interface class AlarmNotificationPlugin {
  Future<bool> initialize(void Function(String? payload) onTap);

  Future<String?> launchPayload();

  Future<void> show(
    int id,
    String title,
    String body,
    String payload,
    String group,
  );

  Future<void> scheduleAt(
    int id,
    String title,
    String body,
    String payload,
    String group,
    DateTime at,
  );

  Future<List<({int id, String? payload})>> pendingRequests();

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

class AndroidNotifier implements PlatformNotifier {
  AndroidNotifier(this._plugin, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AlarmNotificationPlugin _plugin;
  final DateTime Function() _now;
  bool _enabled = false;

  void Function(LocalNotification notification)? _onTap;
  LocalNotification? _launchedBy;

  @override
  set onTap(void Function(LocalNotification notification)? callback) {
    _onTap = callback;
    final launchedBy = _launchedBy;
    _launchedBy = null;
    if (launchedBy != null) callback?.call(launchedBy);
  }

  static const _meetingGroup = 'blick.meeting';
  static const _briefGroup = 'blick.brief';

  @override
  Future<void> start() async {
    try {
      _enabled = await _plugin.initialize(_tapped);
      final payload = await _plugin.launchPayload();
      _launchedBy = payload == null ? null : decodeNotification(payload);
    } on Object {
      _enabled = false;
    }
  }

  @override
  Future<void> scheduleMeetingReminders(
    List<LocalNotification> reminders,
  ) async {
    await clearMeetingReminders();
    for (final reminder in reminders) {
      await schedule(reminder);
    }
  }

  @override
  Future<void> clearMeetingReminders() => _cancelPendingGroup(_meetingGroup);

  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async {
    for (final nudge in nudges) {
      await schedule(nudge);
    }
  }

  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async {
    await cancelDailyBrief();
    await schedule(brief);
  }

  @override
  Future<void> cancelDailyBrief() => _cancelPendingGroup(_briefGroup);

  @override
  Future<void> schedule(LocalNotification notification) async {
    if (!_enabled) return;
    final id = notificationId(notification.id);
    final now = _now();
    final fireAt = notification.fireAt;
    final expiresAt = notification.expiresAt;
    final title = notification.title;
    final body = notificationText(notification);
    final payload = encodeNotification(notification);
    final group = notification.group;
    if (fireAt != null && fireAt.isAfter(now)) {
      await _plugin.scheduleAt(id, title, body, payload, group, fireAt);
    } else if (expiresAt == null || now.isBefore(expiresAt)) {
      await _plugin.show(id, title, body, payload, group);
    }
  }

  @override
  Future<void> cancel(String id) async {
    if (_enabled) await _plugin.cancel(notificationId(id));
  }

  @override
  Future<void> cancelPending(String id) async {
    if (!_enabled) return;
    final numeric = notificationId(id);
    final pending = await _plugin.pendingRequests();
    if (pending.any((request) => request.id == numeric)) {
      await _plugin.cancel(numeric);
    }
  }

  @override
  Future<void> rearm() async {}

  @override
  Future<void> cancelAll() async {
    if (_enabled) await _plugin.cancelAll();
  }

  Future<void> _cancelPendingGroup(String group) async {
    if (!_enabled) return;
    for (final request in await _plugin.pendingRequests()) {
      final payload = request.payload;
      if (payload != null && decodeNotification(payload)?.group == group) {
        await _plugin.cancel(request.id);
      }
    }
  }

  void _tapped(String? payload) {
    final notification = payload == null ? null : decodeNotification(payload);
    if (notification != null) _onTap?.call(notification);
  }
}

class FlutterAlarmNotifications implements AlarmNotificationPlugin {
  FlutterAlarmNotifications({required this.channelNames});

  final Map<String, String> channelNames;
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> initialize(void Function(String? payload) onTap) async =>
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: (response) => onTap(response.payload),
      ) ??
      false;

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true
        ? details?.notificationResponse?.payload
        : null;
  }

  Future<void> requestPermission() async {
    await _android?.requestNotificationsPermission();
  }

  Future<void> requestExactAlarms() async {
    if (await _android?.canScheduleExactNotifications() == false) {
      await _android?.requestExactAlarmsPermission();
    }
  }

  @override
  Future<void> show(
    int id,
    String title,
    String body,
    String payload,
    String group,
  ) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: _details(group, body),
    payload: payload,
  );

  @override
  Future<void> scheduleAt(
    int id,
    String title,
    String body,
    String payload,
    String group,
    DateTime at,
  ) async => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: tz.TZDateTime.from(at, tz.UTC),
    notificationDetails: _details(group, body),
    androidScheduleMode: await _android?.canScheduleExactNotifications() == true
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle,
    payload: payload,
  );

  @override
  Future<List<({int id, String? payload})>> pendingRequests() async => [
    for (final request in await _plugin.pendingNotificationRequests())
      (id: request.id, payload: request.payload),
  ];

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  NotificationDetails _details(String group, String body) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          group,
          channelNames[group] ?? group,
          importance: group == 'blick.meeting'
              ? Importance.high
              : Importance.defaultImportance,
          priority: group == 'blick.meeting'
              ? Priority.high
              : Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(body),
        ),
      );
}
