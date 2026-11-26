// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';

import 'bogenzeit_display.dart';
import 'bogenzeit_reading.dart';
import 'key_value_store.dart';
import 'relative_time.dart';

/// Bogenzeit time for a location the user chose: where on the sun's arc an
/// instant falls, shown in a scale and precision.
class SolarClock {
  static const storageKey = 'solarClock';

  final double latitude;
  final double longitude;
  final Scale scale;
  final Precision precision;
  final bool hidesCivilTime;

  const SolarClock({
    required this.latitude,
    required this.longitude,
    required this.scale,
    required this.precision,
    required this.hidesCivilTime,
  });

  /// Null unless the clock is [enabled] and has a location. An unknown
  /// [scale] or [precision] falls back to the standard one.
  static SolarClock? create({
    required bool enabled,
    required double? latitude,
    required double? longitude,
    required String scale,
    required int precision,
    required bool hidesCivilTime,
  }) {
    if (!enabled || latitude == null || longitude == null) return null;
    return SolarClock(
      latitude: latitude,
      longitude: longitude,
      scale: Scale.values.asNameMap()[scale] ?? Scale.standard,
      precision: _precisionAt(precision),
      hidesCivilTime: hidesCivilTime,
    );
  }

  factory SolarClock.fromJson(Map<String, Object?> json) => SolarClock(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    scale: Scale.values.asNameMap()[json['scale'] as String] ?? Scale.standard,
    precision: _precisionAt(json['precision'] as int),
    hidesCivilTime: json['hidesCivilTime'] as bool,
  );

  static Precision _precisionAt(int index) =>
      index >= 0 && index < Precision.values.length
      ? Precision.values[index]
      : Precision.standard;

  Map<String, Object?> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'scale': scale.name,
    'precision': precision.index,
    'hidesCivilTime': hidesCivilTime,
  };

  static SolarClock? load(KeyValueStore store) {
    final text = store.getString(storageKey);
    if (text == null) return null;
    try {
      return SolarClock.fromJson(jsonDecode(text) as Map<String, Object?>);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  static Future<void> save(SolarClock? clock, KeyValueStore store) {
    if (clock == null) return store.remove(storageKey);
    return store.setString(storageKey, jsonEncode(clock.toJson()));
  }

  DisplayedPosition position(DateTime instant) => DisplayedPosition(
    Reading.at(instant, latitude: latitude, longitude: longitude),
    scale: scale,
    precision: precision,
  );

  String spoken(DisplayedPosition position) {
    final number = position.number;
    if (number == null) return position.glyph.label;
    final unit = position.unit == null ? 'spans' : 'kiloseconds';
    final side = position.side == PositionSide.before ? 'before' : 'after';
    return '$number $unit $side ${position.glyph.label}';
  }

  String spokenRange(DateTime start, DateTime end) =>
      '${spoken(position(start))} to ${spoken(position(end))}';

  String countdown({required DateTime to, required DateTime from}) =>
      'in ${_duration(from: to, to: from).text(scale)}';

  String elapsed({required DateTime since, required DateTime now}) {
    final duration = _duration(from: since, to: now);
    final steps = scale == Scale.spans
        ? duration.displaySpans ?? duration.displayKsSteps
        : duration.displayKsSteps;
    return steps < 1 ? 'just now' : '${duration.text(scale)} ago';
  }

  SolarDuration _duration({required DateTime from, required DateTime to}) =>
      SolarDuration(
        from: from,
        to: to,
        latitude: latitude,
        longitude: longitude,
      );

  @override
  bool operator ==(Object other) =>
      other is SolarClock &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.scale == scale &&
      other.precision == precision &&
      other.hidesCivilTime == hidesCivilTime;

  @override
  int get hashCode =>
      Object.hash(latitude, longitude, scale, precision, hidesCivilTime);
}

/// The countdown to [start]: solar when a clock is set and the meeting is more
/// than a few minutes out, civil ("in 10 min") otherwise.
String meetingCountdown(
  DateTime start, {
  required DateTime referenceDate,
  required SolarClock? clock,
}) {
  if (clock == null ||
      isMeetingImminent(start, referenceDate: referenceDate) ||
      !start.isAfter(referenceDate)) {
    return untilTime(start, referenceDate: referenceDate);
  }
  return clock.countdown(to: start, from: referenceDate);
}

String spokenCountdown(
  DateTime start, {
  required DateTime referenceDate,
  required SolarClock? clock,
}) => meetingCountdown(
  start,
  referenceDate: referenceDate,
  clock: clock,
).replaceAll(' ks', ' kiloseconds');

String meetingTimeSpeech(
  DateTime start,
  DateTime end, {
  required SolarClock? clock,
}) {
  final civil = meetingTimeRange(start, end);
  if (clock == null) return civil;
  final solar = clock.spokenRange(start, end);
  return clock.hidesCivilTime ? solar : '$solar, $civil';
}
