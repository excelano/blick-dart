// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'attachment.dart';
import 'text_trim.dart';

class AttachmentClassifier {
  AttachmentClassifier._();

  /// Resolve raw parts against the HTML body. With no HTML nothing is
  /// referenced, so every part is a real attachment.
  static List<Attachment> classify(
    List<RawAttachmentInput> inputs, {
    String? html,
  }) {
    final referenced = html == null ? <String>{} : referencedContentIds(html);
    return [
      for (final (index, input) in inputs.indexed)
        Attachment(
          id: input.contentId ?? 'klartext-attachment-$index',
          filename: input.filename,
          mimeType: input.mimeType,
          size: input.size,
          contentId: input.contentId,
          disposition: input.disposition,
          isTrulyInline:
              input.contentId != null &&
              referenced.contains(normalize(input.contentId!)),
          sourceId: input.sourceId,
        ),
    ];
  }

  /// Captures the Content-ID token after `cid:`, stopping at the quote, paren,
  /// angle bracket or whitespace that closes the reference.
  static final _cidReference = RegExp(
    r'''cid:([^"'()\s<>]+)''',
    caseSensitive: false,
  );

  /// The Content-IDs the HTML references, normalized for comparison against the
  /// parts' own ids.
  static Set<String> referencedContentIds(String html) => {
    for (final match in _cidReference.allMatches(html))
      normalize(match.group(1)!),
  };

  /// A part's Content-ID arrives wrapped in angle brackets (`<id@host>`) while
  /// the `cid:` URL carries the bare token.
  static String normalize(String contentId) =>
      contentId.replaceAll(RegExp(r'^[<> \t]+|[<> \t]+$'), '').toLowerCase();

  static const _imageExtensions = {
    'png',
    'jpg',
    'jpeg',
    'jfif',
    'gif',
    'bmp',
    'tif',
    'tiff',
    'heic',
    'heif',
    'webp',
    'avif',
    'svg',
  };

  /// An `image/*` MIME type wins; otherwise a known image filename extension.
  static bool isImage({String? mimeType, String? filename}) {
    if (mimeType != null &&
        trimHorizontal(mimeType).toLowerCase().startsWith('image/')) {
      return true;
    }
    if (filename == null) return false;
    return _imageExtensions.contains(_pathExtension(filename).toLowerCase());
  }

  static String _pathExtension(String path) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1);
  }
}
