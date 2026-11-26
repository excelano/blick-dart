// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

String load(String subdirectory, String name) =>
    File('test/klartext/corpus/$subdirectory/$name').readAsStringSync();

void main() {
  group('Corpus seam detection', () {
    test('Gmail HTML reply: reply text visible, original quoted', () {
      final parsed = Klartext.parse(html: load('html', 'gmail-reply.html'));
      expect(parsed.sourceFormat, BodyFormat.html);
      expect(parsed.visible, contains('this looks solid'));
      expect(parsed.visible, contains('ship Friday'));
      expect(parsed.visible, contains('—'));
      expect(parsed.visible, isNot(contains('<')));
      final quoted = parsed.quoted!;
      expect(quoted, contains('Jane Okonkwo'));
      expect(quoted, contains('slide 6'));
      expect(quoted, isNot(contains('ship Friday')));
    });

    test('Outlook OWA reply: divRplyFwdMsg header block quoted', () {
      final parsed = Klartext.parse(
        html: load('html', 'outlook-owa-reply.html'),
      );
      expect(parsed.visible, contains('Approved on my end'));
      expect(parsed.visible, contains('loop in procurement'));
      final quoted = parsed.quoted!;
      expect(quoted, contains('From: Marcus Lindqvist'));
      expect(quoted, contains('discounted rate'));
      expect(parsed.visible, isNot(contains('Marcus Lindqvist')));
    });

    test('Apple Mail reply: blockquote[type=cite] quoted', () {
      final parsed = Klartext.parse(
        html: load('html', 'apple-mail-reply.html'),
      );
      expect(parsed.visible, contains('revised governance matrix'));
      final quoted = parsed.quoted!;
      expect(quoted, contains('Priya Nair'));
      expect(quoted, contains('escalation path'));
      expect(parsed.visible, isNot(contains('escalation path')));
    });

    test('Gmail plain >-quoted reply', () {
      final parsed = Klartext.parse(
        plainText: load('plaintext', 'gmail-quoted.txt'),
      );
      expect(parsed.sourceFormat, BodyFormat.plainText);
      expect(parsed.visible, contains('ship it'));
      expect(parsed.visible, contains('rename the column'));
      final quoted = parsed.quoted!;
      expect(quoted, startsWith('On Mon, Jun 9, 2026'));
      expect(quoted, contains('> Attaching the Q3 portfolio draft'));
      expect(parsed.visible, isNot(contains('Attaching the Q3')));
    });

    test('Outlook plain From:/Sent:/To: header block', () {
      final parsed = Klartext.parse(
        plainText: load('plaintext', 'outlook-header-block.txt'),
      );
      expect(parsed.visible, contains('Approved on my end'));
      final quoted = parsed.quoted!;
      expect(quoted, startsWith('From: Marcus Lindqvist'));
      expect(quoted, contains('discounted rate'));
    });

    test('Apple plain Begin-forwarded-message marker', () {
      final parsed = Klartext.parse(
        plainText: load('plaintext', 'apple-forwarded.txt'),
      );
      expect(parsed.visible, contains('Sharing this for the file'));
      final quoted = parsed.quoted!;
      expect(quoted, startsWith('Begin forwarded message:'));
      expect(quoted, contains('99.9% monthly uptime'));
      expect(parsed.visible, isNot(contains('99.9%')));
    });
  });
}
