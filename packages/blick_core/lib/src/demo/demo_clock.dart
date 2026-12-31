// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import '../logic/wall_clock.dart';

const _lastDaytimeHour = 17;
const _shiftedStartHour = 10;

/// The clock a demo runs on. The sample meetings reach almost six hours past
/// the start, so a demo started in the evening runs on from mid-morning of the
/// same day, and any other keeps the real time.
DateTime Function() demoClock({DateTime Function() now = DateTime.now}) {
  final started = now();
  if (wallClockOf(started).hour <= _lastDaytimeHour) return now;
  final today = startOfDay(started);
  final shift = started.difference(
    wallClockAt(today, today.year, today.month, today.day, _shiftedStartHour),
  );
  return () => now().subtract(shift);
}
