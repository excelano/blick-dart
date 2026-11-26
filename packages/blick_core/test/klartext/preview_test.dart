// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  String preview(String visible, {int? maxLength}) => ParsedBody(
    visible: visible,
    sourceFormat: BodyFormat.plainText,
  ).preview(maxLength: maxLength);

  group('Preview glance', () {
    test('a salutation on its own line is stripped', () {
      expect(
        preview('Hi David,\nThe deck is ready for review.'),
        'The deck is ready for review.',
      );
    });

    test('a same-line salutation is kept', () {
      expect(
        preview('Hi David, can you review the deck?'),
        'Hi David, can you review the deck?',
      );
    });

    test('a trailing valediction is cut for the glance', () {
      expect(
        preview('The numbers check out.\n\nThanks,\nDavid'),
        'The numbers check out.',
      );
    });

    test('a leftover signature is cut even when it was not separated', () {
      expect(
        preview('Heading out now.\n\nSent from my iPhone'),
        'Heading out now.',
      );
    });

    test('image placeholders from HTML-to-text are dropped', () {
      expect(
        preview('[Calendar Icon] Your 3pm is confirmed.'),
        'Your 3pm is confirmed.',
      );
      expect(
        preview('[EXTERNAL] Please verify this request.'),
        '[EXTERNAL] Please verify this request.',
      );
    });

    test('maxLength bounds the glance on a word boundary', () {
      final result = preview(
        'The quarterly portfolio review is scheduled for next Tuesday.',
        maxLength: 30,
      );
      expect(result, 'The quarterly portfolio');
      expect(result.length, lessThanOrEqualTo(30));
    });

    test('a full reply previews down to just the gist', () {
      const body = '''
Hi Jane,

Yes, let's ship Friday. I left two notes on slide 6.

Thanks,
David

On Mon, Jun 9, 2026, Jane <jane@x.com> wrote:
Do we keep the legacy column?''';
      final parsed = Klartext.parse(plainText: body);
      expect(
        parsed.visible,
        "Hi Jane,\n\nYes, let's ship Friday. I left two notes on slide 6.\n\nThanks,\nDavid",
      );
      expect(parsed.signature, isNull);
      expect(parsed.quoted, startsWith('On Mon, Jun 9, 2026'));
      expect(
        parsed.preview(),
        "Yes, let's ship Friday. I left two notes on slide 6.",
      );
    });

    test('preview over visible with no cruft returns it unchanged', () {
      expect(preview('A single clean sentence.'), 'A single clean sentence.');
    });
  });
}
