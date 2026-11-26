// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../summary/summary_theme.dart';

/// The attachments a reader cares about, one row each: the name opens the
/// file and the button beside it saves a copy. Inline parts (signature logos,
/// body images) never appear.
class EmailAttachmentList extends StatelessWidget {
  const EmailAttachmentList({
    super.key,
    required this.attachments,
    required this.onOpen,
    required this.onSave,
    this.busyId,
  });

  final List<Attachment> attachments;
  final ValueChanged<Attachment> onOpen;
  final ValueChanged<Attachment> onSave;

  /// The [Attachment.id] being fetched, which shows a spinner in place of its
  /// paperclip and disables the row.
  final String? busyId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final shown = attachments.userFacing;
    if (shown.isEmpty) return const SizedBox.shrink();
    final accent = context.accentColor;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: accent);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final attachment in shown)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Semantics(
                  button: true,
                  label: l10n.attachmentOpenLabel(
                    attachment.filename ?? l10n.attachmentUnnamed,
                  ),
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: busyId == null ? () => onOpen(attachment) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (busyId == attachment.id)
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else
                            Icon(Icons.attach_file, size: 14, color: accent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              attachment.filename ?? l10n.attachmentUnnamed,
                              style: style,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.attachmentSave,
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                color: context.mutedColor,
                icon: const Icon(Icons.download),
                onPressed: busyId == null ? () => onSave(attachment) : null,
              ),
            ],
          ),
      ],
    );
  }
}
