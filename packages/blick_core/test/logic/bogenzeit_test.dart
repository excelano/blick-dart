// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

Map<String, Object?> vectorFile() =>
    jsonDecode(File('test/logic/bz_vectors.json').readAsStringSync())
        as Map<String, Object?>;

List<Map<String, Object?>> vectorList(String key) =>
    (vectorFile()[key] as List).cast<Map<String, Object?>>();

Reading houston(DateTime t) =>
    Reading.at(t, latitude: 29.76, longitude: -95.37);

final houstonDay = houston(DateTime.parse('2026-11-01T17:08:00Z')).day;

void expectInstantWithin(
  String name,
  String field,
  DateTime actual,
  Map<String, Object?> expected,
) {
  final want = DateTime.parse(expected[field] as String);
  expect(actual.secondsSince(want), closeTo(0, 1), reason: '$name: $field');
}

void expectExpectedInstant(
  String name,
  DateTime? actual,
  Map<String, Object?> expected,
) {
  if (expected['utc'] is! String) {
    expect(actual, isNull, reason: '$name: no instant on a polar day');
    return;
  }
  expect(actual, isNotNull, reason: '$name: no instant');
  expectInstantWithin(name, 'utc', actual!, expected);
}

void main() {
  group('golden vectors', () {
    test('every reading passes', () {
      final vectors = vectorList('vectors');
      expect(vectors, isNotEmpty);
      for (final v in vectors) {
        final name = v['name'] as String;
        final r = Reading.at(
          DateTime.parse(v['utc'] as String),
          latitude: (v['lat'] as num).toDouble(),
          longitude: (v['lon'] as num).toDouble(),
        );
        final e = v['expected'] as Map<String, Object?>;
        final day = r.day;

        expect(day.day.toString(), e['bz_date'], reason: '$name: bz_date');
        expectInstantWithin(name, 'solar_noon_utc', day.noon, e);
        expectInstantWithin(
          name,
          'solar_midnight_start_utc',
          day.midnightStart,
          e,
        );
        expectInstantWithin(name, 'solar_midnight_end_utc', day.midnightEnd, e);
        expect(r.anchor.name, e['anchor'], reason: '$name: anchor');
        expect(
          r.offset,
          closeTo((e['offset_s'] as num).toDouble(), 1),
          reason: '$name: offset_s',
        );
        expect(
          r.displayOffsetKs,
          (e['display_offset_ks'] as num).toDouble(),
          reason: '$name: display_offset_ks',
        );

        final polar = e['polar'] as String?;
        if (polar != null) {
          expect(r.polar?.label, polar, reason: '$name: polar');
          expect(r.span, isNull, reason: '$name: polar has no span');
          expect(r.eighth, isNull, reason: '$name: polar has no eighth');
          continue;
        }
        expectInstantWithin(name, 'sunrise_utc', day.sunrise!, e);
        expectInstantWithin(name, 'sunset_utc', day.sunset!, e);
        expect(
          day.tagbogen!,
          closeTo((e['tagbogen_s'] as num).toDouble(), 1),
          reason: '$name: tagbogen_s',
        );
        final halfNight = e['half_night_s'] as num?;
        if (halfNight != null) {
          expect(
            r.spanSeconds! * 100,
            closeTo(halfNight.toDouble(), 1),
            reason: '$name: half_night_s',
          );
        }
        expect(
          r.span!,
          closeTo((e['span'] as num).toDouble(), 0.001),
          reason: '$name: span',
        );
        expect(r.displaySpan, e['display_span'], reason: '$name: display_span');
        expect(r.eighth?.label, e['eighth'], reason: '$name: eighth');
        expect(r.combinedForm, e['written'], reason: '$name: written');
        expect(r.spanForm, e['written_span'], reason: '$name: written_span');
      }
    });

    test('every duration passes', () {
      final durations = vectorList('durations');
      expect(durations, isNotEmpty);
      for (final v in durations) {
        final name = v['name'] as String;
        final d = SolarDuration(
          from: DateTime.parse(v['from'] as String),
          to: DateTime.parse(v['to'] as String),
          latitude: (v['lat'] as num).toDouble(),
          longitude: (v['lon'] as num).toDouble(),
        );
        final e = v['expected'] as Map<String, Object?>;
        expect(
          d.seconds,
          closeTo((e['seconds'] as num).toDouble(), 1),
          reason: '$name: seconds',
        );
        expect(
          d.displayKsSteps / 10,
          (e['display_ks'] as num).toDouble(),
          reason: '$name: display_ks',
        );
        final spans = e['spans'] as num?;
        if (spans != null) {
          expect(
            d.spans!,
            closeTo(spans.toDouble(), 0.001),
            reason: '$name: spans',
          );
          expect(
            d.displaySpans,
            e['display_spans'],
            reason: '$name: display_spans',
          );
        } else {
          expect(d.spans, isNull, reason: '$name: spans across a polar day');
        }
      }
    });

    test('every instant passes', () {
      final instants = vectorList('instants');
      expect(instants, isNotEmpty);
      for (final v in instants) {
        final day = SolarDay(
          CalendarDay.tryParse(v['bz_date'] as String)!,
          latitude: (v['lat'] as num).toDouble(),
          longitude: (v['lon'] as num).toDouble(),
        );
        expectExpectedInstant(
          v['name'] as String,
          day.instantAtPlace((v['place'] as num).toDouble()),
          v['expected'] as Map<String, Object?>,
        );
      }
    });

    test('every advance passes', () {
      final advances = vectorList('advances');
      expect(advances, isNotEmpty);
      for (final v in advances) {
        final reading = Reading.at(
          DateTime.parse(v['from'] as String),
          latitude: (v['lat'] as num).toDouble(),
          longitude: (v['lon'] as num).toDouble(),
        );
        expectExpectedInstant(
          v['name'] as String,
          reading.after(spans: (v['spans'] as num).toDouble()),
          v['expected'] as Map<String, Object?>,
        );
      }
    });
  });

  group('boundaries', () {
    test('noon glyph appears only from exact solar noon', () {
      final noon = houstonDay.noon;
      final before = houston(noon.plusSeconds(-0.001));
      expect(before.spanForm, '1 ☉');
      expect(before.offsetForm, '0.01 ks ☉');
      expect(before.combinedForm, '1 [0.01 ks] ☉');
      expect(before.eighth, Eighth.forenoon);
      final at = houston(noon);
      expect(at.spanForm, '☉');
      expect(at.offsetForm, '☉');
      expect(at.combinedForm, '☉');
      expect(at.eighth, Eighth.afternoon);
      final after = houston(noon.plusSeconds(150));
      expect(after.spanForm, '☉');
      expect(after.combinedForm, '☉ 0 [0.15 ks]');
    });

    test('sunset shows only at exact sunset and switches anchor', () {
      final sunset = houstonDay.sunset!;
      final before = houston(sunset.plusSeconds(-0.001));
      expect(before.spanForm, '☉ 99');
      expect(before.eighth, Eighth.foreset);
      final at = houston(sunset);
      expect(at.spanForm, '▽');
      expect(at.combinedForm, '100 [23.37 ks] ○');
      expect(at.eighth, Eighth.afterset);
      expect(at.day.day, before.day.day);
    });

    test('sunrise switches anchor back', () {
      final sunrise = houstonDay.sunrise!;
      final before = houston(sunrise.plusSeconds(-0.001));
      expect(before.spanForm, '○ 99');
      expect(before.eighth, Eighth.forerise);
      final at = houston(sunrise);
      expect(at.spanForm, '△');
      expect(at.combinedForm, '100 [19.84 ks] ☉');
      expect(at.eighth, Eighth.afterrise);
    });

    test('an eighth boundary belongs to the eighth it starts', () {
      final day = houstonDay;
      final fifty = day.noon.plusSeconds(-day.halfDay! / 2);
      final justAfter = houston(fifty.plusSeconds(0.001));
      expect(justAfter.spanForm, '50 ☉');
      expect(justAfter.eighth, Eighth.forenoon);
      final justBefore = houston(fifty.plusSeconds(-0.001));
      expect(justBefore.spanForm, '51 ☉');
      expect(justBefore.eighth, Eighth.afterrise);
    });

    test('the kilosecond readout steps every ten seconds', () {
      final noon = houstonDay.noon;
      expect(houston(noon.plusSeconds(9.999)).offsetForm, '☉');
      expect(houston(noon.plusSeconds(10)).offsetForm, '☉ 0.01 ks');
      expect(houston(noon.plusSeconds(-10)).offsetForm, '0.01 ks ☉');
      expect(houston(noon.plusSeconds(-10.001)).offsetForm, '0.02 ks ☉');
      expect(houston(noon.plusSeconds(1234.5)).offsetForm, '☉ 1.23 ks');
    });

    test('the date changes at solar midnight', () {
      final day = houstonDay;
      final last = houston(day.midnightEnd.plusSeconds(-0.001));
      expect(last.day.day.toString(), '2026-11-01');
      expect(last.spanForm, '1 ○');
      final first = houston(day.midnightEnd);
      expect(first.day.day.toString(), '2026-11-02');
      expect(first.spanForm, '○');
      expect(first.eighth, Eighth.aftermid);
      expect(first.day.midnightStart, day.midnightEnd);
    });
  });

  group('calendar', () {
    test('days round-trip and parse', () {
      for (var days = -200000; days < 200000; days += 37) {
        expect(CalendarDay.fromDaysSinceEpoch(days).daysSinceEpoch, days);
      }
      expect(CalendarDay.tryParse('2028-02-29')?.dayOfYear, 60);
      expect(CalendarDay.tryParse('2027-02-29'), isNull);
      final t = DateTime.parse('2026-11-01T17:08:00Z');
      expect(t.microsecondsSinceEpoch, 1793552880 * 1000000);
      expect(DateTime.parse('2026-11-01T11:08:00-06:00'), t);
    });
  });

  group('display', () {
    test('low spans and medium kiloseconds match the written forms', () {
      for (final v in vectorList('vectors')) {
        final name = v['name'] as String;
        final r = Reading.at(
          DateTime.parse(v['utc'] as String),
          latitude: (v['lat'] as num).toDouble(),
          longitude: (v['lon'] as num).toDouble(),
        );
        final expected =
            (v['expected'] as Map<String, Object?>)['written_span'] as String?;
        final spans = DisplayedPosition(
          r,
          scale: Scale.spans,
          precision: Precision.low,
        ).text;
        final polarFallback = DisplayedPosition(
          r,
          scale: Scale.kiloseconds,
          precision: Precision.low,
        ).text;
        expect(spans, expected ?? polarFallback, reason: '$name: spans');
        expect(
          DisplayedPosition(
            r,
            scale: Scale.kiloseconds,
            precision: Precision.medium,
          ).text,
          r.offsetForm,
          reason: '$name: kiloseconds',
        );
      }
    });

    test('precision sets the decimals', () {
      final r = houston(DateTime.parse('2026-11-01T17:08:00Z'));
      String? number(Scale scale, Precision precision) =>
          DisplayedPosition(r, scale: scale, precision: precision).number;
      expect(number(Scale.spans, Precision.low), '18');
      expect(number(Scale.spans, Precision.medium), '17.3');
      expect(number(Scale.spans, Precision.high), '17.28');
      expect(number(Scale.kiloseconds, Precision.low), '3.5');
      expect(number(Scale.kiloseconds, Precision.medium), '3.43');
      expect(number(Scale.kiloseconds, Precision.high), '3.426');
    });

    test('duration text', () {
      SolarDuration houstonDuration(String from, String to) => SolarDuration(
        from: DateTime.parse(from),
        to: DateTime.parse(to),
        latitude: 29.76,
        longitude: -95.37,
      );
      final countdown = houstonDuration(
        '2026-11-01T18:05:06Z',
        '2026-11-01T17:08:00Z',
      );
      expect(countdown.text(Scale.spans), '18 spans');
      expect(countdown.text(Scale.kiloseconds), '3.5 ks');
      final elapsed = houstonDuration(
        '2026-11-01T17:08:00Z',
        '2026-11-01T18:05:06Z',
      );
      expect(elapsed.text(Scale.spans), '17 spans');
      expect(elapsed.text(Scale.kiloseconds), '3.4 ks');
      expect(
        houstonDuration(
          '2026-11-01T18:00:00Z',
          '2026-11-01T18:03:30Z',
        ).text(Scale.spans),
        '1 span',
      );
      final polar = SolarDuration(
        from: DateTime.parse('2027-06-21T10:00:00Z'),
        to: DateTime.parse('2027-06-21T14:00:00Z'),
        latitude: 69.65,
        longitude: 18.96,
      );
      expect(polar.text(Scale.spans), '14.4 ks');
    });
  });
}
