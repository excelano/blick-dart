// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// One slot of a Graph availability view.
enum Availability {
  free('0', 'Free', 0),
  tentative('1', 'Tentative', 2),
  busy('2', 'Busy', 4),
  away('3', 'Away', 5),
  workingElsewhere('4', 'Working elsewhere', 1),
  unknown('?', 'No information', 3);

  /// The character Graph writes for this slot.
  final String code;
  final String label;

  /// Orders slots from least to most blocking when a range holds several.
  final int _rank;

  const Availability(this.code, this.label, this._rank);

  static Availability fromCode(String code) => values.firstWhere(
    (availability) => availability.code == code,
    orElse: () => unknown,
  );

  bool get blocksMeeting => switch (this) {
    free || workingElsewhere => false,
    tentative || busy || away || unknown => true,
  };
}

/// A person's availability over consecutive slots of [interval] from [start].
class FreeBusy {
  final DateTime start;
  final Duration interval;
  final List<Availability> slots;

  const FreeBusy({
    required this.start,
    required this.interval,
    required this.slots,
  });

  /// Reads Graph's availability view, one character per slot.
  factory FreeBusy.fromView({
    required DateTime start,
    required Duration interval,
    required String availabilityView,
  }) => FreeBusy(
    start: start,
    interval: interval,
    slots: [
      for (final code in availabilityView.split(''))
        Availability.fromCode(code),
    ],
  );

  Availability availabilityAt(DateTime date) {
    final index =
        (date.difference(start).inMicroseconds / interval.inMicroseconds)
            .floor();
    return index >= 0 && index < slots.length
        ? slots[index]
        : Availability.unknown;
  }

  /// The most blocking slot from [begin] up to [end].
  Availability availabilityBetween(DateTime begin, DateTime end) {
    var worst = Availability.free;
    for (
      var cursor = begin;
      cursor.isBefore(end);
      cursor = cursor.add(interval)
    ) {
      final slot = availabilityAt(cursor);
      if (slot._rank > worst._rank) worst = slot;
    }
    return worst;
  }

  /// The first slot boundary in the window where every schedule is clear for
  /// [duration], or null.
  static DateTime? firstCommonOpening(
    List<FreeBusy> schedules, {
    required Duration duration,
    required DateTime notBefore,
    required DateTime notAfter,
  }) {
    if (schedules.isEmpty || duration <= Duration.zero) return null;
    final reference = schedules.first;
    final interval = reference.interval;
    final offset = notBefore.difference(reference.start);
    final slotsToSkip = offset.isNegative
        ? 0
        : (offset.inMicroseconds / interval.inMicroseconds).ceil();
    var candidate = reference.start.add(interval * slotsToSkip);
    while (!candidate.add(duration).isAfter(notAfter)) {
      final end = candidate.add(duration);
      if (schedules.every(
        (schedule) =>
            !schedule.availabilityBetween(candidate, end).blocksMeeting,
      )) {
        return candidate;
      }
      candidate = candidate.add(interval);
    }
    return null;
  }
}
