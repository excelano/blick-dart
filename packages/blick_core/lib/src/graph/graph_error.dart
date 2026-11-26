// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// A Microsoft Graph request that came back outside 2xx.
class GraphError implements Exception {
  GraphError({
    required this.status,
    required this.method,
    required this.path,
    this.code,
    this.body = '',
  });

  final int status;
  final String method;
  final String path;

  /// Graph's `error.code` (for example `ErrorItemNotFound`), when the body has one.
  final String? code;
  final String body;

  @override
  String toString() => 'Graph API $method $path returned $status: $body';
}
