// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// One name and address pair the composer can suggest, harvested from the
/// people already in the fetched mail.
class AddressBookEntry {
  final String name;
  final String address;

  const AddressBookEntry({required this.name, required this.address});

  @override
  bool operator ==(Object other) =>
      other is AddressBookEntry &&
      other.name == name &&
      other.address == address;

  @override
  int get hashCode => Object.hash(name, address);
}

/// Recipient type-ahead: extract the token being typed, rank suggestions
/// against it, and splice a chosen address back into the field.
abstract final class RecipientSuggest {
  static const _separators = ',;\n\r';

  static int _lastSeparator(String text) {
    for (var i = text.length - 1; i >= 0; i--) {
      if (_separators.contains(text[i])) return i;
    }
    return -1;
  }

  /// The in-progress recipient: the fragment after the last separator,
  /// trimmed. Empty when the field is empty or ends with a separator.
  static String activeToken(String text) =>
      text.substring(_lastSeparator(text) + 1).trim();

  /// Replaces the in-progress token with [address], keeping the recipients
  /// already typed and a trailing ", " for the next name.
  static String completing(String text, {required String address}) {
    final separator = _lastSeparator(text);
    if (separator < 0) return '$address, ';
    return '${text.substring(0, separator + 1)} $address, ';
  }

  /// Entries whose name or address matches [fragment], best first: a prefix
  /// match ranks above a contains match. De-duplicated by address ignoring
  /// case, capped at [limit]. Empty for a blank fragment.
  static List<AddressBookEntry> matches(
    String fragment,
    List<AddressBookEntry> entries, {
    int limit = 5,
  }) {
    final query = fragment.trim().toLowerCase();
    if (query.isEmpty) return [];

    final prefixed = <AddressBookEntry>[];
    final containing = <AddressBookEntry>[];
    final seen = <String>{};
    for (final entry in entries) {
      final name = entry.name.toLowerCase();
      final address = entry.address.toLowerCase();
      final bool isPrefix = name.startsWith(query) || address.startsWith(query);
      if (!isPrefix && !name.contains(query) && !address.contains(query)) {
        continue;
      }
      if (!seen.add(address)) continue;
      (isPrefix ? prefixed : containing).add(entry);
    }
    return [...prefixed, ...containing].take(limit).toList();
  }
}
