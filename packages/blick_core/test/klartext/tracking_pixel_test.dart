// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

List<String> sources(String html) => RegExp(
  r'\bsrc="([^"]*)"',
).allMatches(html).map((m) => m.group(1)!).toList();

void main() {
  group('Tracking pixels', () {
    test('tracking pixels are left out while other images stay', () {
      const html = '''
<img src="https://x.test/logo.png" width="120" height="40">
<img src="https://x.test/photo.jpg">
<img src="https://x.test/open.gif" width="1" height="1">
<img src="https://x.test/beacon.gif" style="width: 1px; height: 1px">
<img src="https://x.test/hidden.gif" style="display:none">
<img src="https://x.test/pixel.gif" width="5" height="5">''';
      expect(sources(TrackingPixel.neutralized(html)), [
        'https://x.test/logo.png',
        'https://x.test/photo.jpg',
      ]);
    });

    for (final style in [
      'width:0',
      'height: 1px',
      'max-width:1px',
      'MAX-HEIGHT: 0PX',
      'visibility: hidden',
      'color:red; display: none',
    ]) {
      test('style "$style" marks a pixel', () {
        final html = '<img src="https://x.test/a.gif" style="$style">';
        expect(sources(TrackingPixel.neutralized(html)), isEmpty);
      });
    }

    for (final attributes in [
      'width="5" height="6"',
      'width="1"',
      'width="100%" height="1"',
      'style="width:2px; height:2px"',
    ]) {
      test('image with $attributes is larger than the limit', () {
        final html = '<img src="https://x.test/a.gif" $attributes>';
        expect(TrackingPixel.neutralized(html), html);
      });
    }

    test('the element stays and only its remote sources go', () {
      const html =
          '<p><img alt="o" src="https://x.test/o.gif" srcset="https://x.test/o2.gif 2x" width="1" height="1" class="t"></p>';
      final result = TrackingPixel.neutralized(html);
      expect(
        result,
        contains('<img alt="o"   width="1" height="1" class="t">'),
      );
      expect(result, isNot(contains('x.test')));
    });

    test('data: and cid: images are never touched', () {
      const html =
          '<img src="cid:logo@x" width="1" height="1"><img src="data:image/gif;base64,R0lGOD" style="display:none">';
      expect(sources(TrackingPixel.neutralized(html)), [
        'cid:logo@x',
        'data:image/gif;base64,R0lGOD',
      ]);
    });

    test('a repeated address alone is not a pixel', () {
      final html =
          '<img src="https://x.test/icon.png" width="16" height="16">' * 3;
      expect(sources(TrackingPixel.neutralized(html)), hasLength(3));
    });

    test('unquoted, single-quoted and upper-case markup is read', () {
      const html =
          "<IMG SRC=https://x.test/a.gif WIDTH=1 HEIGHT=1><img title='a > b' src='https://x.test/b.gif' style='display:none'>";
      final result = TrackingPixel.neutralized(html);
      expect(result, isNot(contains('x.test')));
      expect(result, contains("title='a > b'"));
    });

    test('isTrackingPixel reads an attribute map', () {
      expect(
        TrackingPixel.isTrackingPixel({'width': '1', 'height': '1'}),
        isTrue,
      );
      expect(
        TrackingPixel.isTrackingPixel({'width': '1px', 'height': '25'}),
        isTrue,
      );
      expect(
        TrackingPixel.isTrackingPixel({'width': '6', 'height': '6'}),
        isFalse,
      );
      expect(TrackingPixel.isTrackingPixel({}), isFalse);
    });
  });

  test('an EmailLink compares by url and text', () {
    final a = EmailLink(url: Uri.parse('https://example.com/'), text: 'Home');
    final b = EmailLink(url: Uri.parse('https://example.com/'), text: 'Home');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });
}
