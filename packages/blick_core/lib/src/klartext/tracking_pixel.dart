// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

class TrackingPixel {
  TrackingPixel._();

  static const maximumArea = 25.0;

  static final _imageTag = RegExp(
    r'''<img\b(?:[^>"']|"[^"]*"|'[^']*')*>''',
    caseSensitive: false,
  );

  static final _attribute = RegExp(
    r'''([^\s"'>/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?''',
  );

  /// `html` with the remote sources of every tracking pixel removed. The
  /// element stays; only its `src` and `srcset` attributes go.
  static String neutralized(String html) =>
      html.replaceAllMapped(_imageTag, (match) => _neutralizedTag(match[0]!));

  static String _neutralizedTag(String tag) {
    final attributes = <String, String>{};
    final remoteSources = <Match>[];
    for (final match in _attribute.allMatches(tag, 4)) {
      final name = match[1]!.toLowerCase();
      if (attributes.containsKey(name)) continue;
      final value = match[2] ?? match[3] ?? match[4] ?? '';
      attributes[name] = value;
      if (name == 'src' && _isRemote(value) ||
          name == 'srcset' && value.split(',').any(_isRemote)) {
        remoteSources.add(match);
      }
    }
    if (remoteSources.isEmpty || !isTrackingPixel(attributes)) return tag;
    var result = tag;
    for (final match in remoteSources.reversed) {
      result = result.replaceRange(match.start, match.end, '');
    }
    return result;
  }

  /// True when an image's attributes (names lower-cased) mark it as a beacon:
  /// a tiny declared size, or a style that shrinks or hides it.
  static bool isTrackingPixel(Map<String, String> attributes) {
    final width = _pixels(attributes['width']);
    final height = _pixels(attributes['height']);
    if (width != null && height != null && width * height <= maximumArea) {
      return true;
    }
    return (attributes['style'] ?? '').split(';').any((declaration) {
      final colon = declaration.indexOf(':');
      if (colon < 0) return false;
      final property = declaration.substring(0, colon).trim().toLowerCase();
      final value = declaration.substring(colon + 1).trim().toLowerCase();
      switch (property) {
        case 'width' || 'height' || 'max-width' || 'max-height':
          final size = _pixels(value);
          return size != null && size <= 1;
        case 'display':
          return value == 'none';
        case 'visibility':
          return value == 'hidden';
        default:
          return false;
      }
    });
  }

  static final _decimal = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$');

  static double? _pixels(String? length) {
    if (length == null) return null;
    final trimmed = length.trim();
    final number =
        (trimmed.endsWith('px')
                ? trimmed.substring(0, trimmed.length - 2)
                : trimmed)
            .trim();
    return _decimal.hasMatch(number) ? double.parse(number) : null;
  }

  static bool _isRemote(String source) {
    final lowered = source.trim().toLowerCase();
    return lowered.startsWith('http://') || lowered.startsWith('https://');
  }
}
