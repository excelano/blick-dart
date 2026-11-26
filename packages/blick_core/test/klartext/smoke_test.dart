// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  test('public types construct and compare', () {
    final body = ParsedBody(
      visible: 'hello',
      sourceFormat: BodyFormat.plainText,
    );
    expect(body.visible, 'hello');
    expect(body.quoted, isNull);
    expect(
      body,
      ParsedBody(visible: 'hello', sourceFormat: BodyFormat.plainText),
    );
  });

  test('userFacing excludes truly inline parts', () {
    final logo = Attachment(
      id: 'logo',
      filename: 'logo.png',
      mimeType: 'image/png',
      size: 1024,
      contentId: 'logo',
      disposition: Disposition.inline,
      isTrulyInline: true,
    );
    final report = Attachment(
      id: 'report',
      filename: 'report.pdf',
      mimeType: 'application/pdf',
      size: 2048,
      disposition: Disposition.attachment,
      isTrulyInline: false,
    );
    expect([logo, report].userFacing, [report]);
    expect([logo, report].hasUserFacing, isTrue);
    expect([logo].hasUserFacing, isFalse);
  });

  test('parse of an unquoted body returns it whole as visible', () {
    final parsed = Klartext.parse(plainText: 'just text');
    expect(parsed.sourceFormat, BodyFormat.plainText);
    expect(parsed.visible, 'just text');
    expect(parsed.quoted, isNull);
  });
}
