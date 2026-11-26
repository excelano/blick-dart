// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'options.dart';
import 'text_trim.dart';

class TextSeam {
  TextSeam._();

  /// Split `body` at the first quoted-history boundary. Everything above it is
  /// `visible`; everything from it down is `quoted`. With no boundary the whole
  /// body is `visible` and `quoted` is null. A body that is entirely quoted
  /// returns an empty `visible`.
  static (String visible, String? quoted) split(
    String body, [
    KlartextOptions options = const KlartextOptions(),
  ]) {
    final normalized = body.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    final cut = _boundaryIndex(lines, options.maxScanLines);
    if (cut == null) return (normalized.trim(), null);

    final visible = lines.sublist(0, cut).join('\n').trim();
    final quoted = lines.sublist(cut).join('\n').trim();
    return (visible, quoted.isEmpty ? null : quoted);
  }

  static final _wroteSuffix = RegExp(r'\bwrote:$');

  /// The index of the first line that begins the quoted history, or null.
  static int? _boundaryIndex(List<String> lines, int? maxScanLines) {
    final limit = maxScanLines == null
        ? lines.length
        : (maxScanLines < lines.length ? maxScanLines : lines.length);
    for (var index = 0; index < limit; index++) {
      final line = trimHorizontal(lines[index]);
      if (line.startsWith('>')) return index;
      if (isForwardOrOriginalMarker(line)) return index;
      if (_isOutlookHeaderBlock(index, lines)) return index;
      if (_wroteSuffix.hasMatch(line)) return _attributionStart(index, lines);
    }
    return null;
  }

  /// An attribution can wrap across lines. Walk back over the contiguous
  /// non-blank block above the "wrote:" line; if that block begins with "On ",
  /// the boundary is its first line.
  static int _attributionStart(int index, List<String> lines) {
    var start = index;
    var cursor = index - 1;
    while (cursor >= 0) {
      final line = trimHorizontal(lines[cursor]);
      if (line.isEmpty) break;
      start = cursor;
      if (line.startsWith('On ')) break;
      cursor -= 1;
    }
    return trimHorizontal(lines[start]).startsWith('On ') ? start : index;
  }

  static final _forwardOrOriginal = RegExp(
    r'^-{2,}\s*(Original Message|Forwarded message)\s*-*$',
    caseSensitive: false,
  );

  /// A dashed "Original Message" or "Forwarded message" separator, or the Apple
  /// Mail "Begin forwarded message:" line.
  static bool isForwardOrOriginalMarker(String line) =>
      _forwardOrOriginal.hasMatch(line) ||
      line.toLowerCase() == 'begin forwarded message:';

  static final _headerLabel = RegExp(
    r'^(from|sent|to|cc|bcc|subject|date|reply-to)\s*:',
    caseSensitive: false,
  );
  static final _fromLabel = RegExp(r'^from\s*:', caseSensitive: false);

  /// A "From:" line followed within a short window by at least one more header
  /// label, so a sentence opening "From: the desk of ..." is not a boundary.
  static bool _isOutlookHeaderBlock(int index, List<String> lines) {
    if (!_fromLabel.hasMatch(trimHorizontal(lines[index]))) return false;
    var labels = 0;
    final end = index + 5 < lines.length ? index + 5 : lines.length;
    for (var i = index; i < end; i++) {
      if (_headerLabel.hasMatch(trimHorizontal(lines[i]))) labels += 1;
    }
    return labels >= 2;
  }
}
