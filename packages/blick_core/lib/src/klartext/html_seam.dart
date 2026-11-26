// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'html_reducer.dart';
import 'text_seam.dart';
import 'text_trim.dart';

class HtmlSeam {
  HtmlSeam._();

  /// Split `html` at the quoted-history container. Returns null when no
  /// container marker is present, leaving the text-marker fallback to decide.
  static (String visible, String? quoted)? split(String html) {
    final document = html_parser.parse(html);
    HtmlReducer.removeDropped(document);

    final Node root = document.body ?? document;
    final block = _seamBlock(document, root);
    if (block == null) return null;

    final nodes = root.nodes;
    var index = nodes.indexWhere((node) => identical(node, block));
    if (index < 0) return null;

    // Forward chrome stranded above the container (empty nodes, a bare
    // "Begin forwarded message:") belongs to the quoted side, as the text path
    // already treats that marker as the seam.
    while (index > 0) {
      final preceding = HtmlReducer.renderNodes([nodes[index - 1]]).trim();
      if (!(preceding.isEmpty || _isForwardChrome(preceding))) break;
      index -= 1;
    }

    final visible = HtmlReducer.renderNodes(nodes.sublist(0, index));
    final quoted = HtmlReducer.renderNodes(nodes.sublist(index));
    return (visible, quoted.isEmpty ? null : quoted);
  }

  /// True when every non-empty line of `text` is a forward or original marker.
  static bool _isForwardChrome(String text) {
    final lines = text
        .split('\n')
        .map(trimHorizontal)
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.isNotEmpty && lines.every(TextSeam.isForwardOrOriginalMarker);
  }

  /// Attribute values are compared case-insensitively, and class and id by
  /// substring, because new Outlook.com rewrites class names with an `x_` prefix
  /// (`x_gmail_quote`). A `blockquote` of any type counts, which covers Apple
  /// Mail's `blockquote[type=cite]`.
  static bool _isQuoteContainer(Element element) {
    if (element.localName == 'blockquote') return true;
    final classes = element.attributes['class']?.toLowerCase() ?? '';
    final id = element.attributes['id']?.toLowerCase() ?? '';
    return classes.contains('gmail_quote') ||
        classes.contains('moz-cite-prefix') ||
        id.contains('divrplyfwdmsg');
  }

  /// The body-level element where quoted history begins: the earliest, in
  /// document order, of every quote container's top-level ancestor. Mapping each
  /// match to its body-level ancestor collapses nested matches onto one split
  /// point.
  static Element? _seamBlock(Document document, Node root) {
    final rootChildren = root.nodes;
    Element? best;
    var bestIndex = -1;
    for (final candidate in document.querySelectorAll('*')) {
      if (!_isQuoteContainer(candidate)) continue;
      final ancestor = _bodyLevelAncestor(candidate, root);
      if (ancestor == null) continue;
      final index = rootChildren.indexWhere(
        (node) => identical(node, ancestor),
      );
      if (index < 0) continue;
      if (best == null || index < bestIndex) {
        best = ancestor;
        bestIndex = index;
      }
    }
    return best;
  }

  /// Walk up from `element` to the ancestor that is a direct child of `root`;
  /// null if `element` is not under `root`.
  static Element? _bodyLevelAncestor(Element element, Node root) {
    var node = element;
    while (true) {
      final parent = node.parentNode;
      if (identical(parent, root)) return node;
      if (parent is! Element) return null;
      node = parent;
    }
  }
}
