// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:timezone/timezone.dart' as tz;

import 'attachment.dart';
import 'attachment_classifier.dart';
import 'forward_trailer.dart';
import 'html_reducer.dart';
import 'html_seam.dart';
import 'options.dart';
import 'parsed_body.dart';
import 'reply_trailer.dart';
import 'signature.dart';
import 'text_seam.dart';

class Klartext {
  Klartext._();

  /// Parse a raw body into structured pieces. Pass whichever representations
  /// are on hand; HTML is preferred when present because container-based quote
  /// detection beats text heuristics.
  ///
  /// Seam detection splits `visible` (the new message) from `quoted` (the
  /// history below it). For HTML it first looks for a quote container; finding
  /// none it reduces to text and runs the text markers, so top-posted mail with
  /// no container still folds. With `separateSignature` on (the default), a
  /// trailing signature is then split off `visible` into `signature`. Raw
  /// attachment parts are resolved against the HTML so each one's inline status
  /// reflects whether the body actually references it.
  static ParsedBody parse({
    String? plainText,
    String? html,
    List<RawAttachmentInput> attachments = const [],
    KlartextOptions options = const KlartextOptions(),
  }) {
    final BodyFormat format;
    final (String visible, String? quoted) seam;
    if (html != null && html.isNotEmpty) {
      format = BodyFormat.html;
      seam =
          HtmlSeam.split(html) ??
          TextSeam.split(plainTextFromHtml(html), options);
    } else {
      format = BodyFormat.plainText;
      seam = TextSeam.split(plainText ?? '', options);
    }

    final (body, signature) = Signature.separate(seam.$1, options);
    return ParsedBody(
      visible: body,
      quoted: seam.$2,
      signature: signature,
      sourceFormat: format,
      attachments: AttachmentClassifier.classify(attachments, html: html),
    );
  }

  /// Reduce HTML to readable plain text: block-aware line breaks, entities
  /// decoded.
  static String plainTextFromHtml(String html) =>
      HtmlReducer.plainTextFromHtml(html);

  /// Build a conventional reply quote trailer for one quoted message: its
  /// attribution line ("On DATE, at TIME, SENDER wrote:"), a blank line,
  /// then `body` with every line prefixed `> `. Pass `date: null` to drop the
  /// "On ..." clause. `sender` is the already-formatted display string; an empty
  /// `body` yields just the attribution. Dates are English-formatted in
  /// `timeZone`, or the local zone when null.
  static String replyQuoteTrailer({
    required String body,
    required String from,
    required DateTime? date,
    tz.Location? timeZone,
  }) => ReplyTrailer.build(
    body: body,
    sender: from,
    date: date,
    timeZone: timeZone,
  );

  /// Build a conventional forwarded-message block for one message: the "Begin
  /// forwarded message:" marker, a From/Date/Subject/To/Cc header (each line
  /// omitted when its field is absent), a blank line, then `body` verbatim, not
  /// `> `-prefixed. `from` and the `to`/`cc` entries are already-formatted
  /// display strings, joined with ", ". The date is stamped in Apple Mail's
  /// forward-header style (long date and short time), in `timeZone` or the local
  /// zone when null.
  static String forwardQuoteTrailer({
    required String body,
    required String from,
    required DateTime? date,
    required String? subject,
    required List<String> to,
    required List<String> cc,
    tz.Location? timeZone,
  }) => ForwardTrailer.build(
    body: body,
    sender: from,
    date: date,
    subject: subject,
    to: to,
    cc: cc,
    timeZone: timeZone,
  );

  /// The Content-IDs an HTML body references via `cid:` URLs, normalized so
  /// they compare directly against a MIME part's own `id@host` in angle brackets Content-ID.
  static Set<String> referencedContentIds(String html) =>
      AttachmentClassifier.referencedContentIds(html);

  /// Normalize one Content-ID the same way, so a caller holding a part's raw
  /// `id@host` in angle brackets can test membership in the set above.
  static String normalizeContentId(String contentId) =>
      AttachmentClassifier.normalize(contentId);

  /// True when an attachment is an image, judged from its MIME type and/or
  /// filename: an `image/*` MIME type wins, otherwise a known image extension.
  static bool isImageAttachment({String? mimeType, String? filename}) =>
      AttachmentClassifier.isImage(mimeType: mimeType, filename: filename);
}
