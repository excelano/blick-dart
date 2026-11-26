// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'wall_clock.dart';

/// A quick choice for when to be reminded about a message. Dates are read in
/// the zone the `now` passed in carries.
enum ReminderPreset {
  inOneHour('In 1 hour'),
  thisEvening('This evening'),
  tomorrowMorning('Tomorrow morning'),
  nextWeek('Next week');

  static const eveningHour = 18;
  static const morningHour = 8;

  final String title;

  const ReminderPreset(this.title);

  /// When the reminder fires, or null when the preset does not apply at [now]:
  /// "this evening" needs the evening to be more than two hours away.
  DateTime? date({required DateTime from}) {
    final now = wallClockOf(from);
    switch (this) {
      case inOneHour:
        return now.add(const Duration(hours: 1));
      case thisEvening:
        final evening = wallClockAt(
          now,
          now.year,
          now.month,
          now.day,
          eveningHour,
        );
        return evening.isAfter(now.add(const Duration(hours: 2)))
            ? evening
            : null;
      case tomorrowMorning:
        return wallClockAt(now, now.year, now.month, now.day + 1, morningHour);
      case nextWeek:
        final daysToMonday = (DateTime.monday - (now.weekday + 2) + 7) % 7;
        return wallClockAt(
          now,
          now.year,
          now.month,
          now.day + 2 + daysToMonday,
          morningHour,
        );
    }
  }

  /// The presets that apply at [at], each with its date.
  static List<({ReminderPreset preset, DateTime date})> available({
    required DateTime at,
  }) => [
    for (final preset in values)
      if (preset.date(from: at) case final date?) (preset: preset, date: date),
  ];
}
