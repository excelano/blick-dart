// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../summary/summary_theme.dart';

/// A message as Klartext's cleaned text: the new content in full and the
/// quoted history folded behind "Show quoted text". A bare forward, which has
/// no new content, shows its quoted part directly.
class EmailTextBody extends StatefulWidget {
  const EmailTextBody({
    super.key,
    required this.parsed,
    this.showEmptyNotice = true,
  });

  final ParsedBody parsed;

  /// Whether an empty message says so; an invite leaves it off because its
  /// meeting line is the content.
  final bool showEmptyNotice;

  @override
  State<EmailTextBody> createState() => _EmailTextBodyState();
}

class _EmailTextBodyState extends State<EmailTextBody> {
  bool _showQuoted = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final visible = widget.parsed.visible.trim();
    final quoted = widget.parsed.quoted?.trim() ?? '';
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: context.mutedColor,
    );

    if (visible.isEmpty && quoted.isEmpty) {
      return widget.showEmptyNotice
          ? Text(
              l10n.previewNoBody,
              style: muted?.copyWith(fontStyle: FontStyle.italic),
            )
          : const SizedBox.shrink();
    }
    final quotedShown = _showQuoted || visible.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visible.isNotEmpty) SelectableText(visible),
        if (quoted.isNotEmpty && visible.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => _showQuoted = !_showQuoted),
            child: Text(
              _showQuoted ? l10n.previewHideQuoted : l10n.previewShowQuoted,
            ),
          ),
        if (quoted.isNotEmpty && quotedShown)
          SelectableText(quoted, style: muted),
      ],
    );
  }
}

/// A message as its HTML. Remote images are blocked unless
/// [allowRemoteImages], tracking pixels never render, and `cid:` images come
/// from the message's own parts.
class EmailHtmlBody extends StatelessWidget {
  const EmailHtmlBody({
    super.key,
    required this.content,
    required this.allowRemoteImages,
    required this.onOpenLink,
  });

  final EmailContent content;
  final bool allowRemoteImages;
  final ValueChanged<Uri> onOpenLink;

  @override
  Widget build(BuildContext context) {
    final html = TrackingPixel.neutralized(content.html ?? '');
    return HtmlWidget(
      html,
      key: ValueKey(allowRemoteImages),
      factoryBuilder: () =>
          EmailImageFactory(allowRemoteImages: allowRemoteImages),
      textStyle: Theme.of(context).textTheme.bodyMedium,
      customWidgetBuilder: (element) => element.localName == 'img'
          ? _image(element.attributes.map((k, v) => MapEntry('$k', v)))
          : null,
      onTapUrl: (url) {
        final uri = Uri.tryParse(url);
        if (uri != null) onOpenLink(uri);
        return true;
      },
    );
  }

  Widget? _image(Map<String, String> attributes) {
    final source = (attributes['src'] ?? '').trim();
    final lowered = source.toLowerCase();
    if (TrackingPixel.isTrackingPixel({
      for (final entry in attributes.entries)
        entry.key.toLowerCase(): entry.value,
    })) {
      return const SizedBox.shrink();
    }
    if (lowered.startsWith('cid:')) {
      final wanted = Klartext.normalizeContentId(source.substring(4));
      for (final part in content.parts) {
        final id = part.contentId;
        if (id != null &&
            part.data != null &&
            Klartext.normalizeContentId(id) == wanted) {
          return Image.memory(part.data!, fit: BoxFit.scaleDown);
        }
      }
      return const SizedBox.shrink();
    }
    return null;
  }
}

/// The one place the HTML renderer can reach the network. Every remote image,
/// `<img>` or CSS `background`, goes through [imageProviderFromNetwork], which
/// yields nothing unless the reader opted in for this message; local file
/// sources never load.
class EmailImageFactory extends WidgetFactory {
  EmailImageFactory({required this.allowRemoteImages});

  final bool allowRemoteImages;

  @override
  ImageProvider? imageProviderFromNetwork(String url) =>
      allowRemoteImages ? super.imageProviderFromNetwork(url) : null;

  @override
  ImageProvider? imageProviderFromFileUri(String url) => null;
}
