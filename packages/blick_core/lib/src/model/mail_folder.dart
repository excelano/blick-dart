// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// A destination the user can file a message into, flattened from Graph's
/// folder tree for a picker.
class MailFolder {
  const MailFolder({
    required this.id,
    required this.displayName,
    required this.depth,
  });

  final String id;
  final String displayName;

  /// 0 for a top-level folder, 1 for a child of one.
  final int depth;

  @override
  bool operator ==(Object other) =>
      other is MailFolder &&
      other.id == id &&
      other.displayName == displayName &&
      other.depth == depth;

  @override
  int get hashCode => Object.hash(id, displayName, depth);
}

/// Graph's well-known folder names, accepted anywhere a folder id is taken.
abstract final class WellKnownFolder {
  static const inbox = 'inbox';
  static const archive = 'archive';

  /// Where Blick moves deleted mail, instead of calling `DELETE`: `/move`
  /// returns the relocated message, so its new id is there for an undo.
  static const deletedItems = 'deleteditems';
}
