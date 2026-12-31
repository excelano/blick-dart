// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

Meeting meeting(
  String id,
  int startHour,
  int endHour, {
  String? iCalUId,
  MeetingResponse response = MeetingResponse.accepted,
  bool isAllDay = false,
}) => Meeting(
  id: id,
  subject: id,
  organizer: 'Organizer',
  start: DateTime.utc(2026, 12, 1, startHour),
  end: DateTime.utc(2026, 12, 1, endHour),
  responseStatus: response,
  hasConflict: false,
  isAllDay: isAllDay,
  iCalUId: iCalUId,
);

Map<String, bool> conflictsById(Iterable<Meeting> meetings) => {
  for (final m in markConflicts(meetings)) m.id: m.hasConflict,
};

void main() {
  group('meetingsOverlap', () {
    test('an all-day event conflicts with nothing', () {
      final holiday = meeting('holiday', 0, 24, isAllDay: true);
      final standup = meeting('standup', 9, 10);
      expect(meetingsOverlap(holiday, standup), isFalse);
      expect(meetingsOverlap(standup, holiday), isFalse);
    });

    test('shared time conflicts, touching ends do not', () {
      expect(
        meetingsOverlap(meeting('a', 9, 11), meeting('b', 10, 12)),
        isTrue,
      );
      expect(
        meetingsOverlap(meeting('a', 9, 10), meeting('b', 10, 12)),
        isFalse,
      );
    });

    test('copies of one event and declined meetings do not conflict', () {
      expect(
        meetingsOverlap(
          meeting('a', 9, 11, iCalUId: 'u'),
          meeting('b', 10, 12, iCalUId: 'u'),
        ),
        isFalse,
      );
      expect(
        meetingsOverlap(
          meeting('a', 9, 11),
          meeting('b', 10, 12, response: MeetingResponse.declined),
        ),
        isFalse,
      );
    });
  });

  group('markConflicts', () {
    test('overlapping meetings conflict', () {
      expect(conflictsById([meeting('a', 9, 11), meeting('b', 10, 12)]), {
        'a': true,
        'b': true,
      });
    });

    test('a declined meeting never conflicts', () {
      final result = conflictsById([
        meeting('a', 9, 11),
        meeting('b', 10, 12, response: MeetingResponse.declined),
      ]);
      expect(result, {'a': false, 'b': false});
    });

    test('the same meeting in two calendars does not conflict with itself', () {
      final result = conflictsById([
        meeting('a', 9, 11, iCalUId: 'uid-1'),
        meeting('b', 9, 11, iCalUId: 'uid-1'),
      ]);
      expect(result, {'a': false, 'b': false});
    });

    test('a third meeting conflicts with both copies of a shared meeting', () {
      final result = conflictsById([
        meeting('a', 9, 11, iCalUId: 'uid-1'),
        meeting('b', 9, 11, iCalUId: 'uid-1'),
        meeting('c', 10, 12),
      ]);
      expect(result, {'a': true, 'b': true, 'c': true});
    });

    test('touching end and start do not conflict', () {
      expect(conflictsById([meeting('a', 9, 10), meeting('b', 10, 11)]), {
        'a': false,
        'b': false,
      });
    });
  });
}
