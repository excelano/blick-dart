// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'bogenzeit_calendar.dart';
import 'bogenzeit_solar.dart';

/// The space between a number and its glyph in a display form.
const _separator = ' ';

enum SolarAnchor {
  noon('☉', '△'),
  midnight('○', '▽');

  final String glyph;

  /// The horizon glyph written for the 100-span position before this anchor:
  /// a triangle after sunrise, an inverted one after sunset.
  final String horizonGlyph;

  const SolarAnchor(this.glyph, this.horizonGlyph);
}

enum Eighth {
  afterrise('Afterrise'),
  forenoon('Forenoon'),
  afternoon('Afternoon'),
  foreset('Foreset'),
  afterset('Afterset'),
  foremid('Foremid'),
  aftermid('Aftermid'),
  forerise('Forerise');

  final String label;

  const Eighth(this.label);

  /// The eighth holding a signed span on an arc: start inclusive, end
  /// exclusive, so exactly the anchor is Afternoon or Aftermid.
  static Eighth of(SolarAnchor anchor, {required double span}) {
    final index = math.min(3, math.max(0, ((span + 100) / 50).floor()));
    return switch (anchor) {
      SolarAnchor.noon => const [afterrise, forenoon, afternoon, foreset],
      SolarAnchor.midnight => const [afterset, foremid, aftermid, forerise],
    }[index];
  }
}

/// A day without a sunrise or sunset.
enum Polar {
  alwaysAbove('always_above'),
  alwaysBelow('always_below');

  final String label;

  const Polar(this.label);
}

/// How dark the night arc is at an instant.
enum NightPhase {
  civilTwilight('civil twilight'),
  nauticalTwilight('nautical twilight'),
  astronomicalTwilight('astronomical twilight'),
  night('night');

  final String label;

  const NightPhase(this.label);
}

/// One Bogenzeit day: the apparent solar day whose noon falls on [day], from
/// its starting midnight (included) to its ending midnight (excluded).
class SolarDay {
  final CalendarDay day;
  final DateTime noon;
  final DateTime midnightStart;
  final DateTime midnightEnd;
  final HalfArc horizon;
  final HalfArc civil;
  final HalfArc nautical;
  final HalfArc astronomical;

  SolarDay._({
    required this.day,
    required this.noon,
    required this.midnightStart,
    required this.midnightEnd,
    required this.horizon,
    required this.civil,
    required this.nautical,
    required this.astronomical,
  });

  factory SolarDay(
    CalendarDay day, {
    required double latitude,
    required double longitude,
  }) {
    HalfArc arc(double altitude) => Solar.halfArc(
      day,
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
    );
    return SolarDay._(
      day: day,
      noon: Solar.noon(day, longitude: longitude),
      midnightStart: Solar.midnight(day.adding(days: -1), longitude: longitude),
      midnightEnd: Solar.midnight(day, longitude: longitude),
      horizon: arc(Solar.horizonAltitude),
      civil: arc(Solar.civilTwilightAltitude),
      nautical: arc(Solar.nauticalTwilightAltitude),
      astronomical: arc(Solar.astronomicalTwilightAltitude),
    );
  }

  Polar? get polar => switch (horizon) {
    ArcSeconds() => null,
    ArcAlwaysAbove() => Polar.alwaysAbove,
    ArcAlwaysBelow() => Polar.alwaysBelow,
  };

  /// Solar noon to sunset, which is also sunrise to solar noon.
  double? get halfDay => horizon.seconds;

  double? get tagbogen => halfDay == null ? null : 2 * halfDay!;

  DateTime? get sunrise => beforeNoon(horizon);

  DateTime? get sunset => afterNoon(horizon);

  /// The morning instant at which the Sun reaches the altitude of [arc].
  DateTime? beforeNoon(HalfArc arc) {
    final seconds = arc.seconds;
    return seconds == null ? null : noon.plusSeconds(-seconds);
  }

  /// The evening instant at which the Sun reaches the altitude of [arc].
  DateTime? afterNoon(HalfArc arc) {
    final seconds = arc.seconds;
    return seconds == null ? null : noon.plusSeconds(seconds);
  }

  /// The instant at [place] spans from the starting midnight, 0 to 400.
  DateTime? instantAtPlace(double place) {
    final rise = sunrise;
    final set = sunset;
    final half = halfDay;
    if (rise == null || set == null || half == null) return null;
    if (place < 100) {
      return midnightStart.plusSeconds(
        rise.secondsSince(midnightStart) * place / 100,
      );
    }
    if (place <= 300) return noon.plusSeconds(half * (place - 200) / 100);
    return midnightEnd.plusSeconds(
      -midnightEnd.secondsSince(set) * (400 - place) / 100,
    );
  }

  /// The night phase at an instant of this day, or null in daylight.
  NightPhase? nightPhase(DateTime t) {
    final fromNoon = t.secondsSince(noon).abs();
    bool within(HalfArc arc) => switch (arc) {
      ArcSeconds(:final seconds) => fromNoon < seconds,
      ArcAlwaysAbove() => true,
      ArcAlwaysBelow() => false,
    };
    if (within(horizon)) return null;
    if (within(civil)) return NightPhase.civilTwilight;
    if (within(nautical)) return NightPhase.nauticalTwilight;
    if (within(astronomical)) return NightPhase.astronomicalTwilight;
    return NightPhase.night;
  }
}

/// The Bogenzeit date of an instant: the label of the solar day that contains
/// it, where a solar day runs from one midnight to the next.
CalendarDay bogenzeitDay(DateTime t, {required double longitude}) {
  final guess = t.plusSeconds(longitude / 15 * 3600).utcDay;
  for (final offset in const [-1, 0, 1]) {
    final d = guess.adding(days: offset);
    final start = Solar.midnight(d.adding(days: -1), longitude: longitude);
    final end = Solar.midnight(d, longitude: longitude);
    if (!start.isAfter(t) && t.isBefore(end)) return d;
  }
  throw StateError('every instant falls in one of three neighbouring days');
}

/// Where an instant sits on its arc, or why it has no arc position.
sealed class Position {
  const Position();
}

class ArcPosition extends Position {
  /// Signed spans from the anchor, negative before, positive after.
  final double span;

  /// The length of one span of this half-arc.
  final double spanSeconds;

  final Eighth eighth;

  const ArcPosition({
    required this.span,
    required this.spanSeconds,
    required this.eighth,
  });
}

class PolarPosition extends Position {
  final Polar polar;

  const PolarPosition(this.polar);
}

class Reading {
  final DateTime instant;
  final double latitude;
  final double longitude;
  final SolarDay day;
  final SolarAnchor anchor;

  /// Signed seconds from the anchor: negative before, positive after.
  final double offset;
  final Position position;
  final NightPhase? nightPhase;

  const Reading._({
    required this.instant,
    required this.latitude,
    required this.longitude,
    required this.day,
    required this.anchor,
    required this.offset,
    required this.position,
    required this.nightPhase,
  });

  factory Reading.at(
    DateTime t, {
    required double latitude,
    required double longitude,
  }) {
    final day = SolarDay(
      bogenzeitDay(t, longitude: longitude),
      latitude: latitude,
      longitude: longitude,
    );
    final rise = day.sunrise;
    final set = day.sunset;
    final halfDay = day.halfDay;
    final SolarAnchor anchor;
    final double offset;
    final Position position;
    if (rise != null && set != null && halfDay != null) {
      if (!rise.isAfter(t) && t.isBefore(set)) {
        final span = _arcSpan(t.secondsSince(day.noon), halfDay);
        anchor = SolarAnchor.noon;
        offset = t.secondsSince(day.noon);
        position = ArcPosition(
          span: span,
          spanSeconds: halfDay / 100,
          eighth: Eighth.of(SolarAnchor.noon, span: span),
        );
      } else {
        final (midnight, halfNight) = !t.isBefore(set)
            ? (day.midnightEnd, day.midnightEnd.secondsSince(set))
            : (day.midnightStart, rise.secondsSince(day.midnightStart));
        final span = _arcSpan(t.secondsSince(midnight), halfNight);
        anchor = SolarAnchor.midnight;
        offset = t.secondsSince(midnight);
        position = ArcPosition(
          span: span,
          spanSeconds: halfNight / 100,
          eighth: Eighth.of(SolarAnchor.midnight, span: span),
        );
      }
    } else {
      final fromNoon = t.secondsSince(day.noon).abs();
      final nearerNoon =
          fromNoon <= t.secondsSince(day.midnightEnd).abs() &&
          fromNoon <= t.secondsSince(day.midnightStart).abs();
      final DateTime anchorTime;
      if (nearerNoon) {
        anchor = SolarAnchor.noon;
        anchorTime = day.noon;
      } else {
        anchor = SolarAnchor.midnight;
        anchorTime = t.isBefore(day.noon) ? day.midnightStart : day.midnightEnd;
      }
      offset = t.secondsSince(anchorTime);
      position = PolarPosition(day.polar!);
    }
    return Reading._(
      instant: t,
      latitude: latitude,
      longitude: longitude,
      day: day,
      anchor: anchor,
      offset: offset,
      position: position,
      nightPhase: day.nightPhase(t),
    );
  }

  double? get span => switch (position) {
    ArcPosition(:final span) => span,
    PolarPosition() => null,
  };

  double? get spanSeconds => switch (position) {
    ArcPosition(:final spanSeconds) => spanSeconds,
    PolarPosition() => null,
  };

  Eighth? get eighth => switch (position) {
    ArcPosition(:final eighth) => eighth,
    PolarPosition() => null,
  };

  Polar? get polar => day.polar;

  /// Spans from the starting midnight of the Bogenzeit day, 0 to 400; null on
  /// a polar day.
  double? get placeInDay {
    final span = this.span;
    if (span == null) return null;
    if (anchor == SolarAnchor.noon) return 200 + span;
    return span >= 0 ? span : 400 + span;
  }

  /// The instant [spans] after this one, or null when a polar day lies between.
  DateTime? after({required double spans}) {
    final start = placeInDay;
    if (start == null) return null;
    final place = start + spans;
    final days = (place / 400).floor();
    final target = day.day.adding(days: days);
    final first = day.day <= target ? day.day : target;
    final crossesPolar = _crossesPolar(
      first,
      days.abs(),
      latitude: latitude,
      longitude: longitude,
    );
    if (crossesPolar) return null;
    return SolarDay(
      target,
      latitude: latitude,
      longitude: longitude,
    ).instantAtPlace(place - 400 * days);
  }

  /// Whole spans, floored toward the past.
  int? get displaySpan => span?.floor();

  /// The offset in tens of seconds, floored toward the past: the kilosecond
  /// readout's two-decimal digit count.
  int get displayOffsetSteps => (offset / 10).floor();

  double get displayOffsetKs => displayOffsetSteps / 100;

  /// `59 ☉`, `☉`, `☉ 3`, and the horizon glyph for the first span after
  /// sunrise or sunset; null on a polar day.
  String? get spanForm {
    final span = displaySpan;
    if (span == null) return null;
    final g = anchor.glyph;
    if (span == -100) return anchor.horizonGlyph;
    if (span < 0) return '${-span}$_separator$g';
    if (span == 0) return g;
    return '$g$_separator$span';
  }

  /// `11.77 ks ☉`, `☉`, `☉ 0.70 ks`.
  String get offsetForm {
    final g = anchor.glyph;
    final steps = displayOffsetSteps;
    if (steps < 0) return '${_ks(-steps)}$_separator$g';
    if (steps == 0) return g;
    return '$g$_separator${_ks(steps)}';
  }

  /// `59 [11.77 ks] ☉`, `☉`, `☉ 3 [0.70 ks]`; null on a polar day.
  String? get combinedForm {
    final span = displaySpan;
    if (span == null) return null;
    final g = anchor.glyph;
    final steps = displayOffsetSteps;
    if (span < 0) return '${-span}$_separator[${_ks(-steps)}]$_separator$g';
    if (span == 0 && steps == 0) return g;
    return '$g$_separator$span$_separator[${_ks(steps)}]';
  }
}

/// The time between two instants at one place, signed: positive when the
/// second is later.
class SolarDuration {
  final double seconds;

  /// Span steps the clock passes; null when a day between has no sunrise or
  /// sunset.
  final double? spans;

  const SolarDuration._(this.seconds, this.spans);

  factory SolarDuration({
    required DateTime from,
    required DateTime to,
    required double latitude,
    required double longitude,
  }) {
    final a = Reading.at(from, latitude: latitude, longitude: longitude);
    final b = Reading.at(to, latitude: latitude, longitude: longitude);
    final days = b.day.day.daysSinceEpoch - a.day.day.daysSinceEpoch;
    final first = a.day.day <= b.day.day ? a.day.day : b.day.day;
    final crossesPolar = _crossesPolar(
      first,
      days.abs(),
      latitude: latitude,
      longitude: longitude,
    );
    final pa = a.placeInDay;
    final pb = b.placeInDay;
    final spans = pa != null && pb != null && !crossesPolar
        ? pb - pa + 400 * days
        : null;
    return SolarDuration._(to.secondsSince(from), spans);
  }

  /// Whole spans, floored toward the past.
  int? get displaySpans => spans?.floor();

  /// Tenths of a kilosecond, floored toward the past.
  int get displayKsSteps => (seconds / 100).floor();

  /// `23 spans`, `1 span` or `4.9 ks`, without direction: whole spans, or one
  /// decimal of kiloseconds when the scale is kiloseconds or the span count is
  /// undefined.
  String text(Scale scale) {
    final spans = displaySpans;
    if (scale == Scale.spans && spans != null) {
      return spans.abs() == 1 ? '1 span' : '${spans.abs()} spans';
    }
    final steps = displayKsSteps.abs();
    return '${steps ~/ 10}.${steps % 10} ks';
  }
}

enum Scale {
  spans('Spans'),
  kiloseconds('Kiloseconds');

  static const standard = spans;

  final String title;

  const Scale(this.title);
}

enum Precision {
  low('Low'),
  medium('Medium'),
  high('High');

  static const standard = medium;

  final String title;

  const Precision(this.title);

  int decimals(Scale scale) => scale == Scale.spans ? index : index + 1;
}

bool _crossesPolar(
  CalendarDay first,
  int daysSpanned, {
  required double latitude,
  required double longitude,
}) {
  for (var i = 0; i <= daysSpanned; i++) {
    final day = SolarDay(
      first.adding(days: i),
      latitude: latitude,
      longitude: longitude,
    );
    if (day.polar != null) return true;
  }
  return false;
}

/// Spans from the anchor, held within the arc: the bounds tests put the
/// instant inside the arc, and the clamp stops a last-bit rounding of the
/// subtraction from showing 101 at exact sunrise.
double _arcSpan(double offset, double halfArc) =>
    math.min(100.0, math.max(-100.0, 100 * offset / halfArc));

/// Hundredths of a kilosecond as `11.77 ks`.
String _ks(int steps) =>
    '${steps ~/ 100}.${(steps % 100).toString().padLeft(2, '0')} ks';
