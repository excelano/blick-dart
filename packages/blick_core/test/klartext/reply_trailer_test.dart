// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  group('Reply quote trailer', () {
    test(
      'attribution line, blank line, then the body with each line prefixed',
      () {
        final trailer = Klartext.replyQuoteTrailer(
          body: 'first\n\nthird',
          from: 'David Anderson <david@x.com>',
          date: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          timeZone: tz.UTC,
        );
        expect(
          trailer,
          'On Jan 1, 1970, at 12:00 AM, David Anderson <david@x.com> wrote:\n'
          '\n'
          '> first\n'
          '>\n'
          '> third',
        );
      },
    );

    test('a null date drops the On-clause', () {
      expect(
        Klartext.replyQuoteTrailer(body: 'hi', from: 'p@x.com', date: null),
        'p@x.com wrote:\n\n> hi',
      );
    });

    test('an empty body yields just the attribution', () {
      expect(
        Klartext.replyQuoteTrailer(body: '', from: 'p@x.com', date: null),
        'p@x.com wrote:',
      );
    });

    test('the zone moves the date and time', () {
      final trailer = Klartext.replyQuoteTrailer(
        body: '',
        from: 'p@x.com',
        date: DateTime.utc(2026, 6, 9, 15, 4),
        timeZone: tz.UTC,
      );
      expect(trailer, 'On Jun 9, 2026, at 3:04 PM, p@x.com wrote:');
    });
  });
}
