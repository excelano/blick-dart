// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// How a part presents itself, per its disposition header. The header is only
/// a claim: the cid join, not this value, decides `isTrulyInline`.
enum Disposition { inline, attachment, unknown }

/// A part as the app's transport reports it, before Klartext resolves whether
/// it is truly inline.
class RawAttachmentInput {
  final String? filename;
  final String mimeType;

  /// Size in bytes, if the transport knows it.
  final int? size;
  final String? contentId;
  final Disposition disposition;

  /// An opaque, transport-owned identifier carried through to the resolved
  /// `Attachment` untouched, so the app can correlate it back to its source for
  /// byte download.
  final String? sourceId;

  const RawAttachmentInput({
    required this.filename,
    required this.mimeType,
    this.size,
    this.contentId,
    required this.disposition,
    this.sourceId,
  });

  @override
  bool operator ==(Object other) =>
      other is RawAttachmentInput &&
      other.filename == filename &&
      other.mimeType == mimeType &&
      other.size == size &&
      other.contentId == contentId &&
      other.disposition == disposition &&
      other.sourceId == sourceId;

  @override
  int get hashCode =>
      Object.hash(filename, mimeType, size, contentId, disposition, sourceId);
}

/// A resolved attachment. `isTrulyInline` is true only when this part's
/// Content-ID is referenced by a `cid:` URL in the displayed HTML, regardless of
/// what the disposition header claims.
class Attachment {
  /// The Content-ID, or a stable synthesized id when there is none.
  final String id;
  final String? filename;
  final String mimeType;
  final int? size;
  final String? contentId;
  final Disposition disposition;
  final bool isTrulyInline;
  final String? sourceId;

  const Attachment({
    required this.id,
    required this.filename,
    required this.mimeType,
    this.size,
    this.contentId,
    required this.disposition,
    required this.isTrulyInline,
    this.sourceId,
  });

  @override
  bool operator ==(Object other) =>
      other is Attachment &&
      other.id == id &&
      other.filename == filename &&
      other.mimeType == mimeType &&
      other.size == size &&
      other.contentId == contentId &&
      other.disposition == disposition &&
      other.isTrulyInline == isTrulyInline &&
      other.sourceId == sourceId;

  @override
  int get hashCode => Object.hash(
    id,
    filename,
    mimeType,
    size,
    contentId,
    disposition,
    isTrulyInline,
    sourceId,
  );
}

extension AttachmentList on List<Attachment> {
  /// Attachments a human cares about: excludes truly inline parts (signature
  /// logos, tracking pixels, body-referenced images).
  List<Attachment> get userFacing =>
      where((attachment) => !attachment.isTrulyInline).toList();

  /// The accurate paperclip predicate, unlike Graph's `hasAttachments`.
  bool get hasUserFacing => userFacing.isNotEmpty;
}
