// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

void main() {
  String reduce(String html) => Klartext.plainTextFromHtml(html);

  group('HTML reducer', () {
    test('inline tags are stripped, text preserved', () {
      expect(
        reduce('<p>Hello <b>bold</b> and <i>italic</i>.</p>'),
        'Hello bold and italic.',
      );
    });

    test('adjacent inline elements do not gain spurious breaks', () {
      expect(reduce('<span>Foo</span><a href="#">bar</a>'), 'Foobar');
    });

    test('<br> becomes a single newline', () {
      expect(
        reduce('Line one<br>Line two<br/>Line three'),
        'Line one\nLine two\nLine three',
      );
    });

    test('block elements separate into paragraphs', () {
      expect(reduce('<div>First</div><div>Second</div>'), 'First\nSecond');
      expect(reduce('<p>One</p><p>Two</p>'), 'One\nTwo');
    });

    test('nested blocks do not double-break', () {
      expect(reduce('<div><div>Inner</div></div>After'), 'Inner\nAfter');
    });

    test('script, style, head, title content is dropped whole', () {
      const html =
          '<html><head><title>Subject</title><style>.x{color:red}</style></head>'
          '<body><script>alert(1)</script><p>Visible</p></body></html>';
      expect(reduce(html), 'Visible');
    });

    test('named, numeric, and hex entities decode', () {
      expect(
        reduce(
          '<p>Tom &amp; Jerry &lt;tag&gt; &#39;quote&#39; &#x2014; end</p>',
        ),
        "Tom & Jerry <tag> 'quote' — end",
      );
      expect(reduce('<p>caf&eacute; na&iuml;ve</p>'), 'café naïve');
    });

    test('non-breaking space becomes an ordinary space', () {
      expect(reduce('<p>A&nbsp;&nbsp;B</p>'), 'A B');
    });

    test('source whitespace and newlines collapse', () {
      expect(
        reduce('<p>Lots\n   of\t\twhitespace   here</p>'),
        'Lots of whitespace here',
      );
    });

    test('list items each land on their own line', () {
      expect(
        reduce('<ul><li>Alpha</li><li>Beta</li><li>Gamma</li></ul>'),
        'Alpha\nBeta\nGamma',
      );
    });

    test('HTML comments contribute nothing', () {
      expect(reduce('<p>Before<!-- hidden note -->After</p>'), 'BeforeAfter');
    });

    test('blank-line runs are capped at one empty line', () {
      expect(reduce('<p>A</p><br><br><br><p>B</p>'), 'A\n\nB');
    });

    test('whitespace between block elements reads as a paragraph gap', () {
      expect(
        reduce('<div>one</div>\n\n\n\n<div>two</div>    trailing   spaces'),
        'one\n\ntwo\ntrailing spaces',
      );
    });

    test('empty and whitespace-only markup reduce to empty', () {
      expect(reduce(''), '');
      expect(reduce('<div>   </div>\n<p>\t</p>'), '');
    });

    test("a blockquote's text is preserved", () {
      expect(
        reduce('<p>My reply</p><blockquote>Original message</blockquote>'),
        'My reply\nOriginal message',
      );
    });
  });
}
