// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:blick_desktop/ui/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2026, 11, 26, 18);
  final end = start.add(const Duration(minutes: 30));

  test('without a solar clock the time is civil only', () {
    final text = meetingTimeText(start, end, clock: null);
    expect(text.secondary, isNull);
    expect(text.primary, meetingTimeRange(start, end));
  });

  test('a solar clock puts the reading first and the civil time beneath', () {
    const clock = SolarClock(
      latitude: 41.9,
      longitude: -87.6,
      scale: Scale.standard,
      precision: Precision.standard,
      hidesCivilTime: false,
    );
    final text = meetingTimeText(start, end, clock: clock);
    expect(text.primary, contains(' – '));
    expect(text.secondary, meetingTimeRange(start, end));

    final hidden = meetingTimeText(
      start,
      end,
      clock: const SolarClock(
        latitude: 41.9,
        longitude: -87.6,
        scale: Scale.standard,
        precision: Precision.standard,
        hidesCivilTime: true,
      ),
    );
    expect(hidden.secondary, isNull);
  });

  test('a reminder time reads on the local wall clock', () {
    final local = DateTime(2026, 11, 26, 21, 30);
    expect(reminderTimeText(local.toUtc()), reminderTimeText(local));
    expect(reminderTimeText(local.toUtc()), matches(RegExp(r'^Thu 9:30\sPM$')));
  });
}
