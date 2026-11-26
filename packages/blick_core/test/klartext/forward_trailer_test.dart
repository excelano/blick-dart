// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  group('Forward quote trailer', () {
    test('full header, then the body reproduced verbatim', () {
      final trailer = Klartext.forwardQuoteTrailer(
        body: 'first\n\nthird',
        from: 'Pat <pat@x.com>',
        date: epoch,
        subject: 'Plan',
        to: ['me@x.com'],
        cc: ['cc@x.com'],
        timeZone: tz.UTC,
      );
      expect(
        trailer,
        'Begin forwarded message:\n'
        '\n'
        'From: Pat <pat@x.com>\n'
        'Date: January 1, 1970 at 12:00 AM\n'
        'Subject: Plan\n'
        'To: me@x.com\n'
        'Cc: cc@x.com\n'
        '\n'
        'first\n'
        '\n'
        'third',
      );
    });

    test('multiple To/Cc recipients are joined with a comma', () {
      final trailer = Klartext.forwardQuoteTrailer(
        body: 'x',
        from: 'Pat <pat@x.com>',
        date: null,
        subject: null,
        to: ['a@x.com', 'b@x.com'],
        cc: ['c@x.com', 'd@x.com'],
        timeZone: tz.UTC,
      );
      expect(
        trailer,
        'Begin forwarded message:\n'
        '\n'
        'From: Pat <pat@x.com>\n'
        'To: a@x.com, b@x.com\n'
        'Cc: c@x.com, d@x.com\n'
        '\n'
        'x',
      );
    });

    test('each absent field omits its header line', () {
      final trailer = Klartext.forwardQuoteTrailer(
        body: 'body',
        from: 'someone',
        date: null,
        subject: '',
        to: [],
        cc: [],
        timeZone: tz.UTC,
      );
      expect(trailer, 'Begin forwarded message:\n\nFrom: someone\n\nbody');
    });

    test('an empty body yields just the marker and header', () {
      final trailer = Klartext.forwardQuoteTrailer(
        body: '',
        from: 'Pat <pat@x.com>',
        date: epoch,
        subject: 'Plan',
        to: [],
        cc: [],
        timeZone: tz.UTC,
      );
      expect(
        trailer,
        'Begin forwarded message:\n'
        '\n'
        'From: Pat <pat@x.com>\n'
        'Date: January 1, 1970 at 12:00 AM\n'
        'Subject: Plan',
      );
    });
  });
}
