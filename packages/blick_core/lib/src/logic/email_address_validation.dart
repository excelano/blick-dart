// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// Validation and parsing for user-typed email recipients. The bar is
/// deliberately lenient: it rejects the obviously broken (missing `@`, empty
/// parts, no dot in the domain) and leaves the final call on delivery to
/// Graph.
abstract final class EmailAddressValidation {
  static final _separators = RegExp(r'[,;\n\r]');

  /// Trims whitespace, unwraps a `Display Name <addr>` form to the bare
  /// address, and checks it has the minimal shape of an SMTP address. Returns
  /// the cleaned address, or null. Case is preserved.
  static String? normalized(String raw) {
    var candidate = raw.trim();
    final open = candidate.lastIndexOf('<');
    final close = candidate.lastIndexOf('>');
    if (open >= 0 && close >= 0 && open < close) {
      candidate = candidate.substring(open + 1, close).trim();
    }
    return isValid(candidate) ? candidate : null;
  }

  /// True when [address] has exactly one `@`, a non-empty local part, and a
  /// domain with a dot and no leading or trailing dot. Assumes it is trimmed.
  static bool isValid(String address) {
    if (address.contains(' ')) return false;
    final parts = address.split('@');
    if (parts.length != 2) return false;
    final local = parts[0];
    final domain = parts[1];
    if (local.isEmpty || domain.isEmpty) return false;
    return domain.contains('.') &&
        !domain.startsWith('.') &&
        !domain.endsWith('.');
  }

  /// Splits a typed recipient line on comma, semicolon and newline. Whitespace
  /// is not a separator, so a pasted `Display Name <addr>` survives. Returns
  /// the valid addresses (order kept, de-duplicated ignoring case) and the raw
  /// pieces that failed to validate.
  static ({List<String> valid, List<String> invalid}) parseList(String raw) {
    final valid = <String>[];
    final invalid = <String>[];
    final seen = <String>{};
    final pieces = raw
        .split(_separators)
        .map((piece) => piece.trim())
        .where((piece) => piece.isNotEmpty);
    for (final piece in pieces) {
      final clean = normalized(piece);
      if (clean == null) {
        invalid.add(piece);
      } else if (seen.add(clean.toLowerCase())) {
        valid.add(clean);
      }
    }
    return (valid: valid, invalid: invalid);
  }

  /// The lowercased domain of an address, or null if it does not validate.
  static String? domainOf(String raw) {
    final clean = normalized(raw);
    if (clean == null) return null;
    return clean.substring(clean.lastIndexOf('@') + 1).toLowerCase();
  }

  /// The valid addresses in a typed line whose domain differs from
  /// [orgDomain], the ones a Teams chat likely cannot reach. Empty when
  /// [orgDomain] is null or blank.
  static List<String> offDomainRecipients(String raw, {String? orgDomain}) {
    final org = orgDomain?.toLowerCase();
    if (org == null || org.isEmpty) return [];
    return parseList(raw).valid.where((a) => domainOf(a) != org).toList();
  }
}
