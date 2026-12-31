// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  test('the sample day fits in the day at any starting hour', () async {
    for (var hour = 0; hour < 24; hour++) {
      final clock = demoClock(now: () => DateTime(2026, 11, 24, hour, 50));
      final result = await DemoGraphApi(now: clock).todaysMeetings();
      final today = [result.next!, ...result.laterToday];
      expect(today, hasLength(4), reason: 'started at $hour:50');
      expect(
        today.every((meeting) => meeting.end.day == 24),
        isTrue,
        reason: 'started at $hour:50',
      );
    }
  });

  test('a demo started in the daytime keeps the real time', () {
    final now = DateTime(2026, 11, 24, 14, 5);
    expect(demoClock(now: () => now)(), now);
  });

  test('a demo started in the evening runs on from mid-morning', () {
    var now = DateTime(2026, 11, 24, 21);
    final clock = demoClock(now: () => now);
    expect(clock(), DateTime(2026, 11, 24, 10));
    now = now.add(const Duration(minutes: 7));
    expect(clock(), DateTime(2026, 11, 24, 10, 7));
  });
}
