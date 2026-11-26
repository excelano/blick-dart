// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

const _replyPrefixes = ['re:', 'fwd:', 'fw:', 'aw:', 'sv:'];

/// A lowercased grouping key for a subject with reply and forward prefixes
/// stripped repeatedly, so "Re: Re: Fwd: Status update" and "Status update"
/// both give "status update".
String normalizedSubjectKey(String subject) {
  var text = subject.trim();
  while (true) {
    final lower = text.toLowerCase();
    final prefix = _replyPrefixes.where(lower.startsWith).firstOrNull;
    if (prefix == null) break;
    text = text.substring(prefix.length).trim();
  }
  return text.toLowerCase();
}
