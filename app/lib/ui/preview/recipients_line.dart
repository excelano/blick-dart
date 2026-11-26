// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../summary/summary_theme.dart';

/// The other people on a message: collapsed to "also to: Alice, Bob +3", and
/// expanded on tap into stacked to and cc lines. The signed-in user is left
/// out, and nothing shows when no one else is on it.
class RecipientsLine extends StatefulWidget {
  const RecipientsLine({
    super.key,
    required this.to,
    required this.cc,
    required this.userAddress,
  });

  final List<Recipient> to;
  final List<Recipient> cc;

  /// The signed-in user's address; blank leaves every recipient in.
  final String userAddress;

  @override
  State<RecipientsLine> createState() => _RecipientsLineState();
}

class _RecipientsLineState extends State<RecipientsLine> {
  bool _expanded = false;

  List<Recipient> _others(List<Recipient> recipients) {
    final me = widget.userAddress.toLowerCase();
    if (me.isEmpty) return recipients;
    return recipients.where((r) => r.address.toLowerCase() != me).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final to = _others(widget.to);
    final cc = _others(widget.cc);
    if (to.isEmpty && cc.isEmpty) return const SizedBox.shrink();

    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.mutedColor);
    String names(List<Recipient> list) =>
        list.map((r) => r.displayName).join(', ');

    final Widget content;
    if (_expanded) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (to.isNotEmpty)
            Text(l10n.previewRecipientsTo(names(to)), style: style),
          if (cc.isNotEmpty)
            Text(l10n.previewRecipientsCc(names(cc)), style: style),
        ],
      );
    } else {
      final all = [...to, ...cc];
      final head = names(all.take(2).toList());
      final extra = all.length - 2;
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              extra > 0
                  ? l10n.previewAlsoToMore(head, extra)
                  : l10n.previewAlsoTo(head),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Icon(Icons.expand_more, size: 16, color: context.mutedColor),
        ],
      );
    }
    return Semantics(
      button: true,
      label: _expanded
          ? l10n.previewHideRecipients
          : l10n.previewShowRecipients,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Align(alignment: Alignment.centerLeft, child: content),
      ),
    );
  }
}
