// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// A recipient on the To or Cc line of an email. [name] is the display name,
/// often empty for external senders; [address] is the SMTP address.
class Recipient {
  const Recipient({required this.name, required this.address});

  final String name;
  final String address;

  String get displayName => name.isEmpty ? address : name;

  @override
  bool operator ==(Object other) =>
      other is Recipient && other.name == name && other.address == address;

  @override
  int get hashCode => Object.hash(name, address);
}
