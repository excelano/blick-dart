// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../summary/summary_theme.dart';

/// What the file picker produced: the files read, and the names of any that
/// could not be.
typedef PickedAttachments = ({
  List<OutgoingAttachment> added,
  List<String> failed,
});

typedef AttachmentPicker = Future<PickedAttachments> Function();

Future<PickedAttachments> pickAttachments() async {
  final files = await openFiles();
  final added = <OutgoingAttachment>[];
  final failed = <String>[];
  for (final file in files) {
    try {
      added.add(
        OutgoingAttachment(
          name: file.name,
          contentType: file.mimeType ?? 'application/octet-stream',
          bytes: await file.readAsBytes(),
        ),
      );
    } catch (_) {
      failed.add(file.name);
    }
  }
  return (added: added, failed: failed);
}

String byteSizeLabel(int bytes) {
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000000) return '${(bytes / 1000).round()} KB';
  return '${NumberFormat('0.#').format(bytes / 1000000)} MB';
}

/// The attach button and one chip per attachment, with its size and a remove
/// button, plus an optional warning line.
class ComposerAttachments extends StatelessWidget {
  const ComposerAttachments({
    super.key,
    required this.attachments,
    required this.onRemove,
    this.onAttach,
    this.notice,
  });

  final List<OutgoingAttachment> attachments;
  final ValueChanged<OutgoingAttachment> onRemove;

  /// Null hides the attach button, as when the message goes out as chat.
  final VoidCallback? onAttach;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onAttach != null)
                IconButton(
                  tooltip: l10n.composeAttach,
                  icon: Icon(Icons.attach_file, color: context.accentColor),
                  onPressed: onAttach,
                ),
              for (final attachment in attachments)
                InputChip(
                  label: Text(
                    '${attachment.name}  ${byteSizeLabel(attachment.bytes.length)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  deleteButtonTooltipMessage: l10n.composeAttachRemove(
                    attachment.name,
                  ),
                  onDeleted: () => onRemove(attachment),
                ),
            ],
          ),
          if (notice != null)
            Text(
              notice!,
              style: theme.textTheme.bodySmall?.copyWith(color: Brand.warning),
            ),
        ],
      ),
    );
  }
}
