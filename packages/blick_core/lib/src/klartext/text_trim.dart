// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

final _horizontalEdge = RegExp(
  '^[\t \u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+'
  '|[\t \u00a0\u1680\u2000-\u200a\u202f\u205f\u3000]+\$',
);

/// Trims spaces and tabs from both ends, leaving line breaks in place.
String trimHorizontal(String text) => text.replaceAll(_horizontalEdge, '');
