// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import 'bogenzeit_calendar.dart';

/// How long the Sun takes from solar noon to reach an altitude, or why it
/// never does on that date.
sealed class HalfArc {
  const HalfArc();

  double? get seconds;
}

final class ArcSeconds extends HalfArc {
  @override
  final double seconds;

  const ArcSeconds(this.seconds);
}

/// The Sun stays above the altitude all day.
final class ArcAlwaysAbove extends HalfArc {
  const ArcAlwaysAbove();

  @override
  double? get seconds => null;
}

/// The Sun never reaches the altitude.
final class ArcAlwaysBelow extends HalfArc {
  const ArcAlwaysBelow();

  @override
  double? get seconds => null;
}

/// NOAA general solar position: the fractional-year series for the equation
/// of time and the declination, and the three results Bogenzeit takes from
/// them: solar noon, the half arc from noon to a given altitude, and solar
/// midnight. Accuracy against the real Sun is about a minute.
abstract final class Solar {
  /// Sun's center at sunrise and sunset: the upper limb on a sea-level
  /// horizon, refraction included.
  static const horizonAltitude = -0.833;
  static const civilTwilightAltitude = -6.0;
  static const nauticalTwilightAltitude = -12.0;
  static const astronomicalTwilightAltitude = -18.0;

  /// Equation of time in minutes and declination in radians, for a UTC date
  /// and a fractional UTC hour.
  static ({double equationOfTime, double declination}) terms(
    CalendarDay day, {
    required double utcHour,
  }) {
    final g =
        2 *
        math.pi /
        day.daysInYear *
        ((day.dayOfYear - 1) + (utcHour - 12) / 24);
    final eot =
        229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
    final decl =
        0.006918 -
        0.399912 * math.cos(g) +
        0.070257 * math.sin(g) -
        0.006758 * math.cos(2 * g) +
        0.000907 * math.sin(2 * g) -
        0.002697 * math.cos(3 * g) +
        0.00148 * math.sin(3 * g);
    return (equationOfTime: eot, declination: decl);
  }

  /// Solar noon of the solar day labelled [day], at a longitude in degrees,
  /// east positive.
  static DateTime noon(CalendarDay day, {required double longitude}) {
    final approxHour = 12 - longitude / 15;
    final eot = terms(day, utcHour: approxHour).equationOfTime;
    final minutes = 720 - 4 * longitude - eot;
    return day.midnightUtc.plusSeconds(minutes * 60);
  }

  /// Seconds from solar noon to the Sun's center reaching [altitude], the same
  /// on both sides of noon. The declination is evaluated at solar noon's UTC
  /// hour and minute with the seconds dropped, so event times agree with the
  /// reference vectors.
  static HalfArc halfArc(
    CalendarDay day, {
    required double latitude,
    required double longitude,
    required double altitude,
  }) {
    final sod = noon(day, longitude: longitude).secondsOfUtcDay;
    final utcHour =
        (sod / 3600).floorToDouble() + ((sod % 3600) / 60).floorToDouble() / 60;
    final decl = terms(day, utcHour: utcHour).declination;
    final phi = latitude * math.pi / 180;
    final x =
        (math.sin(altitude * math.pi / 180) - math.sin(phi) * math.sin(decl)) /
        (math.cos(phi) * math.cos(decl));
    if (x < -1) return const ArcAlwaysAbove();
    if (x > 1) return const ArcAlwaysBelow();
    return ArcSeconds(math.acos(x) * 180 / math.pi * 240);
  }

  /// Solar midnight after the solar day labelled [day]: the midpoint between
  /// that day's noon and the next day's.
  static DateTime midnight(CalendarDay day, {required double longitude}) {
    final n1 = noon(day, longitude: longitude);
    final n2 = noon(day.adding(days: 1), longitude: longitude);
    return n1.plusSeconds(n2.secondsSince(n1) / 2);
  }
}
