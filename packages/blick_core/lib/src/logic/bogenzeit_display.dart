// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'bogenzeit_reading.dart';

enum Glyph {
  noon('☉', 'solar noon'),
  midnight('○', 'solar midnight'),
  sunrise('△', 'sunrise'),
  sunset('▽', 'sunset');

  final String character;
  final String label;

  const Glyph(this.character, this.label);

  static Glyph ofAnchor(SolarAnchor anchor) =>
      anchor == SolarAnchor.noon ? noon : midnight;

  static Glyph horizonBefore(SolarAnchor anchor) =>
      anchor == SolarAnchor.noon ? sunrise : sunset;
}

enum PositionSide { before, after }

/// A reading rounded to what the chosen scale and precision display.
class DisplayedPosition {
  final Glyph glyph;
  final String? number;
  final PositionSide side;
  final String? unit;

  const DisplayedPosition._({
    required this.glyph,
    required this.number,
    required this.side,
    required this.unit,
  });

  factory DisplayedPosition(
    Reading reading, {
    required Scale scale,
    required Precision precision,
  }) {
    final span = reading.span;
    if (scale == Scale.spans && span != null) {
      final decimals = precision.decimals(Scale.spans);
      final factor = _power(decimals);
      final steps = (span * factor).floor();
      final side = steps < 0 ? PositionSide.before : PositionSide.after;
      if (steps == -100 * factor) {
        return DisplayedPosition._(
          glyph: Glyph.horizonBefore(reading.anchor),
          number: null,
          side: side,
          unit: null,
        );
      }
      return DisplayedPosition._(
        glyph: Glyph.ofAnchor(reading.anchor),
        number: steps == 0 ? null : _decimal(steps.abs(), decimals),
        side: side,
        unit: null,
      );
    }
    final decimals = precision.decimals(Scale.kiloseconds);
    final steps = (reading.offset / _power(3 - decimals)).floor();
    return DisplayedPosition._(
      glyph: Glyph.ofAnchor(reading.anchor),
      number: steps == 0 ? null : _decimal(steps.abs(), decimals),
      side: steps < 0 ? PositionSide.before : PositionSide.after,
      unit: 'ks',
    );
  }

  String get text {
    final number = this.number;
    if (number == null) return glyph.character;
    final value = unit == null ? number : '$number $unit';
    return side == PositionSide.before
        ? '$value ${glyph.character}'
        : '${glyph.character} $value';
  }
}

int _power(int n) {
  var result = 1;
  for (var i = 0; i < n; i++) {
    result *= 10;
  }
  return result;
}

String _decimal(int steps, int decimals) {
  if (decimals == 0) return '$steps';
  final factor = _power(decimals);
  return '${steps ~/ factor}.${(steps % factor).toString().padLeft(decimals, '0')}';
}
