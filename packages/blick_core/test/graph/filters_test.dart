// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  final sent = DateTime.utc(2026, 11, 26, 10);

  bool unread({
    bool? isHidden,
    String messageType = 'message',
    bool hasSenderUser = true,
    DateTime? sentAt,
    DateTime? lastRead,
  }) => isUnreadChat(
    isHidden: isHidden,
    messageType: messageType,
    hasSenderUser: hasSenderUser,
    sent: sentAt ?? sent,
    lastRead: lastRead,
  );

  group('isUnreadChat', () {
    test('a never-opened chat is unread', () => expect(unread(), isTrue));

    test('newer than the read mark is unread', () {
      expect(
        unread(lastRead: sent.subtract(const Duration(minutes: 1))),
        isTrue,
      );
    });

    test('read at or after the last message is read', () {
      expect(unread(lastRead: sent), isFalse);
      expect(unread(lastRead: sent.add(const Duration(minutes: 1))), isFalse);
    });

    test('hidden, system and senderless chats are never unread', () {
      expect(unread(isHidden: true), isFalse);
      expect(unread(messageType: 'systemEventMessage'), isFalse);
      expect(unread(hasSenderUser: false), isFalse);
    });

    test('an empty message type counts as a message', () {
      expect(unread(messageType: ''), isTrue);
    });

    test('a missing sent time is not unread', () {
      expect(
        isUnreadChat(
          isHidden: false,
          messageType: 'message',
          hasSenderUser: true,
          sent: null,
          lastRead: null,
        ),
        isFalse,
      );
    });

    test('an old unread chat still counts', () {
      expect(unread(sentAt: DateTime.utc(2019)), isTrue);
    });
  });

  group('isAttendableMeeting', () {
    test('cancelled and declined are not attendable', () {
      expect(
        isAttendableMeeting(isCancelled: true, response: 'accepted'),
        isFalse,
      );
      expect(
        isAttendableMeeting(isCancelled: false, response: 'declined'),
        isFalse,
      );
    });

    test('everything else is', () {
      expect(isAttendableMeeting(isCancelled: null, response: null), isTrue);
      expect(
        isAttendableMeeting(isCancelled: false, response: 'organizer'),
        isTrue,
      );
      expect(
        isAttendableMeeting(isCancelled: false, response: 'notResponded'),
        isTrue,
      );
    });
  });

  group('todayMeetingWindow', () {
    final chicago = tz.getLocation('America/Chicago');

    test('runs from now to the start of the next local day', () {
      final now = tz.TZDateTime(chicago, 2026, 11, 26, 14, 30);
      final window = todayMeetingWindow(now: now);
      expect(window.start, now);
      expect(window.end, tz.TZDateTime(chicago, 2026, 11, 27));
    });

    test('follows a 25-hour day at the end of daylight saving', () {
      final now = tz.TZDateTime(chicago, 2026, 11, 1, 8);
      final window = todayMeetingWindow(now: now);
      expect(
        window.end.difference(tz.TZDateTime(chicago, 2026, 11, 1)),
        const Duration(hours: 25),
      );
    });
  });
}
