// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  String plain(String html) => Klartext.plainTextFromHtml(html);

  test('strips tags and keeps paragraph breaks', () {
    expect(plain('<p>Hello</p><p>World</p>'), 'Hello\nWorld');
  });

  test('turns breaks into newlines', () {
    expect(plain('one<br>two<br/>three'), 'one\ntwo\nthree');
  });

  test('decodes named and numeric entities', () {
    expect(plain('Tom &amp; Jerry &lt;3 &#33; &#x41;'), 'Tom & Jerry <3 ! A');
  });

  test('does not decode an ampersand twice', () {
    expect(plain('&amp;lt;'), '&lt;');
  });

  test('drops style and script blocks', () {
    expect(
      plain('<style>p{color:red}</style><p>Hi</p><script>x()</script>'),
      'Hi',
    );
  });

  test('collapses runs of blank lines', () {
    expect(plain('a<br><br><br><br>b'), 'a\n\nb');
  });
}
