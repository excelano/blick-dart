// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

class KlartextOptions {
  /// Split a detected signature into `ParsedBody.signature` instead of leaving
  /// it in `visible`.
  final bool separateSignature;

  /// Upper bound on the line scan for signature and seam markers, for very
  /// large bodies; null scans the whole body.
  final int? maxScanLines;

  const KlartextOptions({this.separateSignature = true, this.maxScanLines});

  @override
  bool operator ==(Object other) =>
      other is KlartextOptions &&
      other.separateSignature == separateSignature &&
      other.maxScanLines == maxScanLines;

  @override
  int get hashCode => Object.hash(separateSignature, maxScanLines);
}
