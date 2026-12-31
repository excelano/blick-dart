// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final testNow = DateTime(2026, 11, 26, 10);

Meeting meetingAt(
  Duration fromNow, {
  MeetingResponse status = MeetingResponse.accepted,
  bool hasConflict = false,
  String? joinUrl = 'https://teams.example/join',
  String subject = 'Planning',
}) => Meeting(
  id: 'm1',
  subject: subject,
  organizer: 'Ada Lovelace',
  organizerEmail: 'ada@example.com',
  start: testNow.add(fromNow),
  end: testNow.add(fromNow + const Duration(minutes: 30)),
  joinUrl: joinUrl,
  responseStatus: status,
  hasConflict: hasConflict,
);

Email emailWith({
  bool isRead = false,
  bool isFlagged = false,
  String? meetingMessageType,
  DateTime? meetingStart,
  DateTime? meetingEnd,
  bool meetingIsAllDay = false,
}) => Email(
  id: 'e1',
  subject: 'Quarterly numbers',
  from: 'Grace Hopper',
  fromAddress: 'grace@example.com',
  preview: 'Please review the attached.',
  received: testNow.subtract(const Duration(minutes: 5)),
  isRead: isRead,
  isFlagged: isFlagged,
  meetingMessageType: meetingMessageType,
  meetingStart: meetingStart,
  meetingEnd: meetingEnd,
  meetingIsAllDay: meetingIsAllDay,
);

Future<void> pumpWidget(WidgetTester tester, Widget child) {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    BlickApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: 600, child: child),
        ),
      ),
    ),
  );
}

class QuietNotifier implements Notifier {
  @override
  Future<void> scheduleMeetingReminders(List<LocalNotification> r) async {}
  @override
  Future<void> clearMeetingReminders() async {}
  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async {}
  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async {}
  @override
  Future<void> cancelDailyBrief() async {}
  @override
  Future<void> schedule(LocalNotification notification) async {}
  @override
  Future<void> cancel(String id) async {}
  @override
  Future<void> cancelPending(String id) async {}
  @override
  Future<void> rearm() async {}
  @override
  Future<void> cancelAll() async {}
}
