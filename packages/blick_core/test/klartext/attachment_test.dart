// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

RawAttachmentInput input(
  String? filename,
  String mime,
  Disposition disposition, {
  String? cid,
}) => RawAttachmentInput(
  filename: filename,
  mimeType: mime,
  contentId: cid,
  disposition: disposition,
);

void main() {
  group('Attachment classification', () {
    test('a part referenced by cid: in the HTML is truly inline', () {
      const html = '<p>See chart:</p><img src="cid:chart@x">';
      final logo = input(
        'chart.png',
        'image/png',
        Disposition.inline,
        cid: 'chart@x',
      );
      final parsed = Klartext.parse(html: html, attachments: [logo]);
      expect(parsed.attachments.first.isTrulyInline, isTrue);
      expect(parsed.attachments.hasUserFacing, isFalse);
      expect(parsed.attachments.userFacing, isEmpty);
    });

    test('an inline part nobody references is a real attachment', () {
      const html = '<p>No images here.</p>';
      final orphan = input(
        'logo.png',
        'image/png',
        Disposition.inline,
        cid: 'logo@x',
      );
      final parsed = Klartext.parse(html: html, attachments: [orphan]);
      expect(parsed.attachments.first.isTrulyInline, isFalse);
      expect(parsed.attachments.hasUserFacing, isTrue);
      expect(parsed.attachments.userFacing, hasLength(1));
    });

    test('a part with no Content-ID is never inline', () {
      const html = '<img src="cid:something@x">';
      final report = input(
        'report.pdf',
        'application/pdf',
        Disposition.attachment,
      );
      final parsed = Klartext.parse(html: html, attachments: [report]);
      expect(parsed.attachments.first.isTrulyInline, isFalse);
      expect(parsed.attachments.hasUserFacing, isTrue);
    });

    test('angle-bracketed Content-IDs match the bare cid: token', () {
      const html = '<img src="cid:image001@01D8">';
      final part = input(
        'image001.png',
        'image/png',
        Disposition.inline,
        cid: '<image001@01D8>',
      );
      final parsed = Klartext.parse(html: html, attachments: [part]);
      expect(parsed.attachments.first.isTrulyInline, isTrue);
    });

    test('cid: in an inline style url() also counts as a reference', () {
      const html = '<div style="background:url(cid:bg@x)">hello</div>';
      final bg = input('bg.png', 'image/png', Disposition.inline, cid: 'bg@x');
      final parsed = Klartext.parse(html: html, attachments: [bg]);
      expect(parsed.attachments.first.isTrulyInline, isTrue);
    });

    test('a plain-text-only message has no inline parts', () {
      final part = input(
        'photo.jpg',
        'image/jpeg',
        Disposition.inline,
        cid: 'photo@x',
      );
      final parsed = Klartext.parse(
        plainText: 'no html here',
        attachments: [part],
      );
      expect(parsed.attachments.first.isTrulyInline, isFalse);
      expect(parsed.attachments.hasUserFacing, isTrue);
    });

    test('a missing Content-ID gets a stable synthesized id', () {
      final part = input('doc.pdf', 'application/pdf', Disposition.attachment);
      final parsed = Klartext.parse(plainText: 'body', attachments: [part]);
      expect(parsed.attachments.first.id, 'klartext-attachment-0');
    });

    test('sourceId rides through untouched and defaults to null', () {
      final tagged = RawAttachmentInput(
        filename: 'report.pdf',
        mimeType: 'application/pdf',
        size: 4096,
        disposition: Disposition.attachment,
        sourceId: 'graph-att-id-123',
      );
      final untagged = input('notes.txt', 'text/plain', Disposition.attachment);
      final parsed = Klartext.parse(
        plainText: 'body',
        attachments: [tagged, untagged],
      );
      expect(parsed.attachments.first.sourceId, 'graph-att-id-123');
      expect(parsed.attachments.last.sourceId, isNull);
    });

    test('a mixed set splits into the referenced logo and the real one', () {
      const html =
          '<p>Quarterly numbers attached.</p><img src="cid:siglogo@x">';
      final logo = input(
        'siglogo.png',
        'image/png',
        Disposition.inline,
        cid: 'siglogo@x',
      );
      final report = input(
        'Q3.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        Disposition.attachment,
      );
      final parsed = Klartext.parse(html: html, attachments: [logo, report]);
      expect(parsed.attachments, hasLength(2));
      expect(parsed.attachments.userFacing.map((a) => a.filename), ['Q3.xlsx']);
      expect(parsed.attachments.hasUserFacing, isTrue);
    });

    test('referencedContentIds collects every cid: token, normalized', () {
      const html = '''
<p>See chart:</p><img src="cid:Chart@X">
<div style="background:url(cid:bg@x)">hi</div>
''';
      expect(Klartext.referencedContentIds(html), {'chart@x', 'bg@x'});
    });

    test('normalizeContentId strips the brackets and lowercases', () {
      final referenced = Klartext.referencedContentIds(
        '<img src="cid:image001@01D8">',
      );
      expect(Klartext.normalizeContentId('<image001@01D8>'), 'image001@01d8');
      expect(
        referenced.contains(Klartext.normalizeContentId('<image001@01D8>')),
        isTrue,
      );
    });

    test('the public API agrees with classification on the same message', () {
      const html = '<p>x</p><img src="cid:logo@x">';
      final logo = input(
        'logo.png',
        'image/png',
        Disposition.inline,
        cid: '<logo@x>',
      );
      final classified = Klartext.parse(
        html: html,
        attachments: [logo],
      ).attachments.first;
      final preSelected = Klartext.referencedContentIds(
        html,
      ).contains(Klartext.normalizeContentId('<logo@x>'));
      expect(classified.isTrulyInline, preSelected);
      expect(preSelected, isTrue);
    });
  });

  group('Image classification', () {
    bool isImage(String? mime, String? name) =>
        Klartext.isImageAttachment(mimeType: mime, filename: name);

    test('an image/* MIME type is an image regardless of filename', () {
      expect(isImage('image/png', null), isTrue);
      expect(isImage('image/jpeg', 'noextension'), isTrue);
      expect(isImage('image/heic', 'weird.dat'), isTrue);
    });

    test('the MIME prefix test is case- and whitespace-insensitive', () {
      expect(isImage('IMAGE/PNG', null), isTrue);
      expect(isImage('  image/gif  ', null), isTrue);
    });

    test('a generic or absent MIME type falls back to the extension', () {
      expect(isImage('application/octet-stream', 'photo.png'), isTrue);
      expect(isImage(null, 'scan.HEIC'), isTrue);
    });

    test('both .tif and .tiff are recognized', () {
      expect(isImage(null, 'fax.tif'), isTrue);
      expect(isImage(null, 'fax.tiff'), isTrue);
    });

    test('a non-image part is not an image by MIME or by extension', () {
      expect(isImage('application/pdf', 'report.pdf'), isFalse);
      expect(isImage('text/calendar', 'invite.ics'), isFalse);
      expect(isImage(null, 'archive.zip'), isFalse);
    });

    test('nil inputs or a name with no extension are not images', () {
      expect(isImage(null, null), isFalse);
      expect(isImage(null, 'README'), isFalse);
      expect(isImage(null, ''), isFalse);
    });
  });
}
