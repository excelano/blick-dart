// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

class OutgoingAttachment {
  const OutgoingAttachment({
    required this.name,
    required this.contentType,
    required this.bytes,
  });

  /// The ceiling on all attachments of one message, which Graph takes inline.
  static const maxTotalBytes = 3000000;

  final String name;
  final String contentType;
  final Uint8List bytes;
}
