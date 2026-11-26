// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

class Preview {
  Preview._();

  // A salutation on its own line, so "Hi David, please review" on one line stays.
  static final _salutation = RegExp(
    r'^(hi|hello|hey|dear|greetings|good\s+(morning|afternoon|evening|day))\b[^\n,!]{0,60}[,!]\s*\n',
    caseSensitive: false,
  );

  // Leftover signature, for when separateSignature was off.
  static final _signatureMarker = RegExp(
    r'\n+(--\s*\n|Sent from my [^\n]{0,30}|Sent from Outlook[^\n]*|Get Outlook for[^\n]*|Sent via [^\n]*)',
    caseSensitive: false,
  );

  // A valediction on its own line; the comma keeps a casual "Thanks!" mid-text.
  static final _valediction = RegExp(
    r'\n+(Thanks|Thank you|Regards|Best|Best regards|Kind regards|Cheers|Sincerely|Best wishes|Take care|Warm regards|All the best)\s*,\s*\n',
    caseSensitive: false,
  );

  // A horizontal-rule line; Outlook fences sections with long underscore runs.
  static final _separatorLine = RegExp(r'(^|\n+)[_\-=]{4,}');

  // Image placeholders an HTML-to-text pass leaves: "[Calendar Icon]",
  // "[cid:...]", "[logo.png]". Real bracketed text like "[EXTERNAL]" survives.
  static final _imagePlaceholder = RegExp(
    r'\[[^\]\n]*(?:cid:|\.(?:png|jpe?g|gif|svg|bmp|webp|tiff?|ico)\b|\b(?:image|images|icon|logo|photo|picture|graphic|graphics|banner|avatar|thumbnail|headshot|spacer|pixel)\b)[^\]\n]*\]',
    caseSensitive: false,
  );
  static final _emptyBracket = RegExp(r'\[[ \t]*\]');
  static final _horizontalSpace = RegExp(r'[^\S\n]{2,}');
  static final _blankLines = RegExp(r'\n([ \t]*\n)+');

  /// Clean `visible` to a glance and optionally bound its length.
  static String glance(String visible, {int? maxLength}) {
    var text = visible
        .replaceAll(_imagePlaceholder, '')
        .replaceAll(_emptyBracket, '')
        .replaceAll(_horizontalSpace, ' ');
    text = _cutAtEarliestMarker(text);
    text = _stripLeadingSalutation(text);
    text = text.replaceAll(_blankLines, '\n').trim();
    return _bound(text, maxLength);
  }

  /// Cut at the earliest leftover signature, valediction or separator line. A
  /// cut at position zero yields an empty preview, which is right for content
  /// that opens with a separator.
  static String _cutAtEarliestMarker(String text) {
    final starts = [
      _signatureMarker,
      _valediction,
      _separatorLine,
    ].map((pattern) => pattern.firstMatch(text)?.start).nonNulls;
    if (starts.isEmpty) return text;
    return text.substring(0, starts.reduce((a, b) => a < b ? a : b));
  }

  static String _stripLeadingSalutation(String text) {
    final match = _salutation.firstMatch(text);
    return match == null ? text : text.substring(match.end);
  }

  /// Bound to `maxLength` characters, backing up to the last word boundary so
  /// the glance never ends mid-word.
  static String _bound(String text, int? maxLength) {
    if (maxLength == null || text.runes.length <= maxLength) return text;
    final cut = String.fromCharCodes(text.runes.take(maxLength));
    final lastSpace = cut.lastIndexOf(RegExp(r'[ \n]'));
    return (lastSpace < 0 ? cut : cut.substring(0, lastSpace)).trim();
  }
}
