// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

class HtmlReducer {
  HtmlReducer._();

  /// Block-level tags whose boundaries a reader sees as line breaks. Inline
  /// tags are absent on purpose: they must not introduce breaks.
  static const _blockTags = {
    'p', 'div', 'li', 'tr', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', //
    'ul', 'ol', 'table', 'blockquote', 'section', 'article',
    'header', 'footer', 'pre', 'figure', 'figcaption',
    'dl', 'dt', 'dd', 'main', 'nav', 'aside', 'address',
  };

  /// Whole subtrees that never contribute visible text.
  static const droppedSelector = 'script, style, head, title, noscript';

  static String plainTextFromHtml(String html) {
    final document = html_parser.parse(html);
    removeDropped(document);
    final out = _Output();
    _renderChildren(document.body ?? document, out);
    return _tidy(out.text);
  }

  static void removeDropped(Document document) {
    for (final element in document.querySelectorAll(droppedSelector)) {
      element.remove();
    }
  }

  /// Reduce a slice of one parent's children to text with the same rules as a
  /// full body, so the seam splitter's halves read like a standalone reduction.
  static String renderNodes(Iterable<Node> nodes) {
    final out = _Output();
    for (final node in nodes) {
      _renderNode(node, out);
    }
    return _tidy(out.text);
  }

  static void _renderChildren(Node node, _Output out) {
    for (final child in node.nodes) {
      _renderNode(child, out);
    }
  }

  static void _renderNode(Node node, _Output out) {
    if (node is Text) {
      out.add(_collapseWhitespace(node.data));
    } else if (node is Element) {
      final tag = node.localName!.toLowerCase();
      switch (tag) {
        case 'br':
          out.add('\n');
        case 'hr':
          _ensureNewline(out);
        default:
          if (_blockTags.contains(tag)) {
            _ensureNewline(out);
            _renderChildren(node, out);
            _ensureNewline(out);
          } else {
            _renderChildren(node, out);
          }
      }
    }
  }

  static final _whitespaceRun = RegExp(r'\s+');

  /// HTML collapses every run of whitespace to a single space; non-breaking
  /// spaces become ordinary spaces.
  static String _collapseWhitespace(String raw) =>
      raw.replaceAll('\u00a0', ' ').replaceAll(_whitespaceRun, ' ');

  /// Append a newline only when the buffer is not already at a line break.
  static void _ensureNewline(_Output out) {
    if (out.hasText && !out.endsWithNewline) out.add('\n');
  }

  static final _spaceRun = RegExp(r'[ \t]+');
  static final _spacesAroundNewline = RegExp(r'[ \t]*\n[ \t]*');
  static final _newlineRun = RegExp(r'\n{3,}');

  static String _tidy(String text) => text
      .replaceAll(_spaceRun, ' ')
      .replaceAll(_spacesAroundNewline, '\n')
      .replaceAll(_newlineRun, '\n\n')
      .trim();
}

class _Output {
  final _buffer = StringBuffer();
  bool _endsWithNewline = false;

  bool get hasText => _buffer.isNotEmpty;
  bool get endsWithNewline => _endsWithNewline;
  String get text => _buffer.toString();

  void add(String text) {
    if (text.isEmpty) return;
    _buffer.write(text);
    _endsWithNewline = text.endsWith('\n');
  }
}
