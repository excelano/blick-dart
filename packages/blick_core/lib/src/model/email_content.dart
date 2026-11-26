// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import '../klartext/attachment.dart';
import '../klartext/klartext.dart';
import '../klartext/options.dart';
import '../klartext/parsed_body.dart';

/// One MIME part of a fetched message. [data] holds the decoded bytes of a
/// part whose bytes were fetched, which an inline `cid:` image needs.
class EmailPart {
  const EmailPart({
    this.filename,
    required this.mimeType,
    this.contentId,
    this.disposition = Disposition.unknown,
    this.data,
    this.sourceId,
  });

  final String? filename;
  final String mimeType;
  final String? contentId;
  final Disposition disposition;
  final Uint8List? data;

  /// The Graph attachment id, carried through Klartext untouched so a chosen
  /// attachment can be downloaded.
  final String? sourceId;
}

/// A fetched message's renderable content: HTML when the message has it,
/// plain text otherwise, and its attachment parts.
class EmailContent {
  const EmailContent({this.html, this.plainText, this.parts = const []});

  final String? html;
  final String? plainText;
  final List<EmailPart> parts;

  /// The Klartext parse of this message, with the part bytes dropped.
  ParsedBody parsed({KlartextOptions options = const KlartextOptions()}) =>
      Klartext.parse(
        plainText: plainText,
        html: html,
        attachments: [
          for (final part in parts)
            RawAttachmentInput(
              filename: part.filename,
              mimeType: part.mimeType,
              size: part.data?.length,
              contentId: part.contentId,
              disposition: part.disposition,
              sourceId: part.sourceId,
            ),
        ],
        options: options,
      );
}
