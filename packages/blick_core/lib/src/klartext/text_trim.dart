// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

final _horizontalEdge = RegExp(r'^[\t    -   　]+|[\t    -   　]+$');

/// Trims spaces and tabs from both ends, leaving line breaks in place.
String trimHorizontal(String text) => text.replaceAll(_horizontalEdge, '');
