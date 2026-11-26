// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  group('Seam detection, plain text', () {
    test('a >-quoted line opens the quote', () {
      final parsed = Klartext.parse(
        plainText: 'My reply.\n\n> original line one\n> original line two',
      );
      expect(parsed.visible, 'My reply.');
      expect(parsed.quoted, '> original line one\n> original line two');
      expect(parsed.sourceFormat, BodyFormat.plainText);
    });

    test('a single-line On ... wrote: attribution is the seam', () {
      final parsed = Klartext.parse(
        plainText:
            'Sounds good.\n\nOn Jun 9, 2026, at 3:00 PM, John <j@x.com> wrote:\nThe original.',
      );
      expect(parsed.visible, 'Sounds good.');
      expect(
        parsed.quoted,
        'On Jun 9, 2026, at 3:00 PM, John <j@x.com> wrote:\nThe original.',
      );
    });

    test('a wrapped attribution folds from its On line', () {
      final parsed = Klartext.parse(
        plainText:
            'Thanks!\n\nOn Mon, Jun 9, 2026 at 3:00 PM\nJohn Smith <j@x.com> wrote:\nOriginal.',
      );
      expect(parsed.visible, 'Thanks!');
      expect(
        parsed.quoted,
        'On Mon, Jun 9, 2026 at 3:00 PM\nJohn Smith <j@x.com> wrote:\nOriginal.',
      );
    });

    test(
      'an attribution with no On prefix stands alone on its wrote: line',
      () {
        final parsed = Klartext.parse(
          plainText: 'Reply text.\n\nJohn Smith wrote:\nOriginal.',
        );
        expect(parsed.visible, 'Reply text.');
        expect(parsed.quoted, 'John Smith wrote:\nOriginal.');
      },
    );

    test('-----Original Message----- is the seam', () {
      final parsed = Klartext.parse(
        plainText: 'See below.\n\n-----Original Message-----\nFrom: someone',
      );
      expect(parsed.visible, 'See below.');
      expect(parsed.quoted, '-----Original Message-----\nFrom: someone');
    });

    test('Begin forwarded message: is the seam', () {
      final parsed = Klartext.parse(
        plainText: 'FYI.\n\nBegin forwarded message:\n\nFrom: someone',
      );
      expect(parsed.visible, 'FYI.');
      expect(parsed.quoted, startsWith('Begin forwarded message:'));
    });

    test('a Gmail/Outlook-web forwarded-message line is the seam', () {
      final parsed = Klartext.parse(
        plainText:
            'FYI, see below.\n\n---------- Forwarded message ----------\nFrom: Alice <a@x.com>\nSubject: Q3',
      );
      expect(parsed.visible, 'FYI, see below.');
      expect(
        parsed.quoted,
        startsWith('---------- Forwarded message ----------'),
      );
    });

    test('a bare Gmail/Outlook-web forward leaves visible empty', () {
      final parsed = Klartext.parse(
        plainText:
            '---------- Forwarded message ----------\nFrom: Alice <a@x.com>\nSubject: Q3\n\nThe actual content.',
      );
      expect(parsed.visible, isEmpty);
      expect(
        parsed.quoted,
        startsWith('---------- Forwarded message ----------'),
      );
    });

    test('an Outlook From:/Sent:/To: header block is the seam', () {
      const body = '''
Here are my notes.

From: John Smith <j@x.com>
Sent: Monday, June 9, 2026 3:00 PM
To: David Anderson <d@y.com>
Subject: Re: Notes

Original body.''';
      final parsed = Klartext.parse(plainText: body);
      expect(parsed.visible, 'Here are my notes.');
      expect(parsed.quoted, startsWith('From: John Smith'));
    });

    test('a lone From: line with no second label is not a seam', () {
      const body = 'From: the desk of the CEO, a quick note about the picnic.';
      final parsed = Klartext.parse(plainText: body);
      expect(parsed.visible, body);
      expect(parsed.quoted, isNull);
    });

    test('no marker leaves the whole body visible', () {
      const body = 'Just a plain note with no quoting at all.\nSecond line.';
      final parsed = Klartext.parse(plainText: body);
      expect(parsed.visible, body);
      expect(parsed.quoted, isNull);
    });

    test('a bare forward (entirely quoted) yields empty visible', () {
      final parsed = Klartext.parse(plainText: '> only quoted\n> nothing new');
      expect(parsed.visible, '');
      expect(parsed.quoted, '> only quoted\n> nothing new');
    });

    test('maxScanLines bounds the scan so a late marker is not reached', () {
      const body = 'line 1\nline 2\nline 3\n> quoted starts on line 4';
      final bounded = Klartext.parse(
        plainText: body,
        options: const KlartextOptions(maxScanLines: 3),
      );
      expect(bounded.quoted, isNull);
      expect(
        Klartext.parse(plainText: body).quoted,
        '> quoted starts on line 4',
      );
    });

    test('CRLF line endings are normalized before scanning', () {
      final parsed = Klartext.parse(plainText: 'Reply.\r\n\r\n> quoted');
      expect(parsed.visible, 'Reply.');
      expect(parsed.quoted, '> quoted');
    });
  });

  group('Seam detection, HTML containers', () {
    test("Gmail's gmail_quote container is the seam", () {
      const html = '''
<div dir="ltr">My reply text.</div>
<div class="gmail_quote">
  <div class="gmail_attr">On Mon, Jun 9, 2026, John wrote:</div>
  <blockquote class="gmail_quote">Original message.</blockquote>
</div>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'My reply text.');
      expect(parsed.quoted, contains('Original message.'));
      expect(parsed.quoted, contains('On Mon, Jun 9, 2026, John wrote:'));
      expect(parsed.sourceFormat, BodyFormat.html);
    });

    test('an x_-prefixed gmail_quote class is still matched', () {
      const html = '''
<div>My reply.</div>
<div class="x_gmail_quote">Quoted history here.</div>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'My reply.');
      expect(parsed.quoted, 'Quoted history here.');
    });

    test('class and id values match regardless of case', () {
      final gmail = Klartext.parse(
        html: '<div>Reply.</div><div class="X_Gmail_Quote">Quoted.</div>',
      );
      expect(gmail.visible, 'Reply.');
      expect(gmail.quoted, 'Quoted.');
      final outlook = Klartext.parse(
        html: '<div>Reply.</div><div id="DIVRPLYFWDMSG">Quoted.</div>',
      );
      expect(outlook.visible, 'Reply.');
      expect(outlook.quoted, 'Quoted.');
    });

    test(
      'divRplyFwdMsg after an <hr> is the seam, hr leaves no stray rule',
      () {
        const html = '''
<div>Here is my answer.</div>
<hr>
<div id="divRplyFwdMsg"><b>From:</b> John<br><b>Sent:</b> Monday</div>''';
        final parsed = Klartext.parse(html: html);
        expect(parsed.visible, 'Here is my answer.');
        expect(parsed.quoted, contains('From: John'));
      },
    );

    test("Apple Mail's blockquote[type=cite] is the seam", () {
      const html = '''
<div>My reply.</div>
<br>
<blockquote type="cite">The original message body.</blockquote>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'My reply.');
      expect(parsed.quoted, 'The original message body.');
    });

    test('a bare HTML forward folds the forward chrome into quoted', () {
      const html = '''
<div></div>
<div><br>Begin forwarded message:<br></div>
<blockquote type="cite"><div><b>From:</b> Alice<br><b>Subject:</b> Hi</div></blockquote>
<blockquote type="cite"><div>The forwarded content.</div></blockquote>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, isEmpty);
      expect(parsed.quoted, contains('Begin forwarded message:'));
      expect(parsed.quoted, contains('The forwarded content.'));
    });

    test('a real cover note above an HTML forward stays visible', () {
      const html = '''
<div>Please review.</div>
<div>Begin forwarded message:</div>
<blockquote type="cite"><div>The forwarded content.</div></blockquote>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'Please review.');
      expect(parsed.quoted, contains('Begin forwarded message:'));
    });

    test("Thunderbird's moz-cite-prefix attribution opens the quote", () {
      const html = '''
<div>Reply body.</div>
<div class="moz-cite-prefix">On 6/9/26, John wrote:</div>
<blockquote type="cite">Original.</blockquote>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'Reply body.');
      expect(parsed.quoted, startsWith('On 6/9/26, John wrote:'));
      expect(parsed.quoted, contains('Original.'));
    });

    test('nested quote containers collapse to one body-level split', () {
      const html = '''
<div>Top reply.</div>
<div class="gmail_quote"><blockquote>inner quoted</blockquote></div>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'Top reply.');
      expect(parsed.quoted, 'inner quoted');
    });

    test('HTML with no container falls back to text markers', () {
      const html = '''
<div>My top-posted reply.</div>
<div>On Jun 9, 2026, John &lt;j@x.com&gt; wrote:</div>
<div>The quoted original.</div>''';
      final parsed = Klartext.parse(html: html);
      expect(parsed.visible, 'My top-posted reply.');
      expect(
        parsed.quoted,
        startsWith('On Jun 9, 2026, John <j@x.com> wrote:'),
      );
      expect(parsed.sourceFormat, BodyFormat.html);
    });

    test('HTML with no quote at all stays entirely visible', () {
      final parsed = Klartext.parse(
        html: '<p>Just a note.</p><p>Nothing quoted.</p>',
      );
      expect(parsed.visible, 'Just a note.\nNothing quoted.');
      expect(parsed.quoted, isNull);
    });

    test('HTML is preferred over plain text when both are supplied', () {
      final parsed = Klartext.parse(
        plainText: 'ignored plain text',
        html:
            '<div>From HTML.</div><blockquote type="cite">quoted</blockquote>',
      );
      expect(parsed.visible, 'From HTML.');
      expect(parsed.quoted, 'quoted');
      expect(parsed.sourceFormat, BodyFormat.html);
    });
  });
}
