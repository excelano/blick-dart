// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'attachment.dart';
import 'preview.dart';

/// Which representation `Klartext.parse` actually worked from.
enum BodyFormat { plainText, html }

/// A parsed view of one message body, split at the seam between the new
/// content and the quoted history below it.
class ParsedBody {
  /// The new content: the sender's own reply, above the seam.
  final String visible;

  /// History and everything below the seam; null when there is none.
  final String? quoted;

  /// The detected signature block, separated out when
  /// `KlartextOptions.separateSignature` is on; null otherwise or when none is
  /// found.
  final String? signature;
  final BodyFormat sourceFormat;
  final List<Attachment> attachments;

  const ParsedBody({
    required this.visible,
    this.quoted,
    this.signature,
    required this.sourceFormat,
    this.attachments = const [],
  });

  /// An aggressively cleaned single glance of the new content: salutation,
  /// leftover signature and trailing valediction removed, image placeholders
  /// dropped, optionally bounded to `maxLength` on a word boundary. Lossy by
  /// design; `visible` and `quoted` stay intact.
  String preview({int? maxLength}) =>
      Preview.glance(visible, maxLength: maxLength);

  @override
  bool operator ==(Object other) =>
      other is ParsedBody &&
      other.visible == visible &&
      other.quoted == quoted &&
      other.signature == signature &&
      other.sourceFormat == sourceFormat &&
      _sameAttachments(other.attachments);

  bool _sameAttachments(List<Attachment> others) {
    if (others.length != attachments.length) return false;
    for (var i = 0; i < others.length; i++) {
      if (others[i] != attachments[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    visible,
    quoted,
    signature,
    sourceFormat,
    Object.hashAll(attachments),
  );
}
