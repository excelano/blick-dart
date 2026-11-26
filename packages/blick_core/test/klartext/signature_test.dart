// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  group('Signature separation', () {
    test('the RFC 3676 "-- " delimiter separates the signature', () {
      final parsed = Klartext.parse(
        plainText: "Let's meet Thursday.\n\n-- \nDavid Anderson\nExcelano",
      );
      expect(parsed.visible, "Let's meet Thursday.");
      expect(parsed.signature, 'David Anderson\nExcelano');
    });

    test('a bare "--" still separates', () {
      final parsed = Klartext.parse(plainText: 'Approved.\n--\nSent by David');
      expect(parsed.visible, 'Approved.');
      expect(parsed.signature, 'Sent by David');
    });

    test('a mobile signature is separated', () {
      final parsed = Klartext.parse(
        plainText: 'On my way.\n\nSent from my iPhone',
      );
      expect(parsed.visible, 'On my way.');
      expect(parsed.signature, 'Sent from my iPhone');
    });

    test('an auto-appended Outlook footer is separated', () {
      final parsed = Klartext.parse(
        plainText: 'Will do.\n\nGet Outlook for iOS',
      );
      expect(parsed.visible, 'Will do.');
      expect(parsed.signature, 'Get Outlook for iOS');
    });

    test('separateSignature off leaves the signature in visible', () {
      final parsed = Klartext.parse(
        plainText: "Let's meet Thursday.\n\n-- \nDavid Anderson",
        options: const KlartextOptions(separateSignature: false),
      );
      expect(parsed.signature, isNull);
      expect(parsed.visible, "Let's meet Thursday.\n\n-- \nDavid Anderson");
    });

    test('no delimiter leaves the body whole with no signature', () {
      final parsed = Klartext.parse(
        plainText: 'Just a note, no sign-off here.',
      );
      expect(parsed.visible, 'Just a note, no sign-off here.');
      expect(parsed.signature, isNull);
    });

    test('a line of dashes that is not the delimiter is not a signature', () {
      final parsed = Klartext.parse(
        plainText: 'Section one.\n----\nSection two.',
      );
      expect(parsed.signature, isNull);
      expect(parsed.visible, 'Section one.\n----\nSection two.');
    });

    test('seam, signature, and body all separate in one parse', () {
      const body = '''
Thanks, that works for me.

--
David

On Jun 9, 2026, John <j@x.com> wrote:
Can you make Thursday?''';
      final parsed = Klartext.parse(plainText: body);
      expect(parsed.visible, 'Thanks, that works for me.');
      expect(parsed.signature, 'David');
      expect(parsed.quoted, startsWith('On Jun 9, 2026'));
    });
  });
}
