// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'options.dart';
import 'text_trim.dart';

class Signature {
  Signature._();

  /// Split `text` into its body and a trailing signature. The signature is null
  /// when separation is disabled or no delimiter is found, leaving `text` whole
  /// as the body.
  static (String body, String? signature) separate(
    String text,
    KlartextOptions options,
  ) {
    if (!options.separateSignature) return (text, null);

    final lines = text.split('\n');
    final bounds = _signatureBounds(lines);
    if (bounds == null) return (text, null);

    final body = lines.sublist(0, bounds.bodyEnd).join('\n').trim();
    final signature = lines.sublist(bounds.signatureStart).join('\n').trim();
    return (body, signature.isEmpty ? null : signature);
  }

  static final _mobile = RegExp(
    r'^(sent from my .{0,30}|sent from outlook.*|get outlook for.*|sent via .*)$',
    caseSensitive: false,
  );

  /// The `--` delimiter is a marker only, so the signature starts on the line
  /// after it; a mobile or auto footer is itself part of the signature.
  static ({int bodyEnd, int signatureStart})? _signatureBounds(
    List<String> lines,
  ) {
    for (final (index, raw) in lines.indexed) {
      final line = trimHorizontal(raw);
      if (line == '--') return (bodyEnd: index, signatureStart: index + 1);
      if (_mobile.hasMatch(line)) {
        return (bodyEnd: index, signatureStart: index);
      }
    }
    return null;
  }
}
