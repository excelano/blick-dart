// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../lists/browse_list_support.dart';

const _indentPerLevel = 20.0;

/// Asks which folder to move a message to; completes with null when
/// cancelled.
Future<MailFolder?> showMoveToFolderDialog(
  BuildContext context, {
  required Future<List<MailFolder>> Function() loadFolders,
}) => showDialog<MailFolder>(
  context: context,
  builder: (context) => MoveToFolderDialog(
    loadFolders: loadFolders,
    onChosen: (folder) => Navigator.of(context).pop(folder),
    onCancel: () => Navigator.of(context).pop(),
  ),
);

class MoveToFolderDialog extends StatefulWidget {
  const MoveToFolderDialog({
    super.key,
    required this.loadFolders,
    required this.onChosen,
    required this.onCancel,
  });

  final Future<List<MailFolder>> Function() loadFolders;
  final ValueChanged<MailFolder> onChosen;
  final VoidCallback onCancel;

  @override
  State<MoveToFolderDialog> createState() => _MoveToFolderDialogState();
}

class _MoveToFolderDialogState extends State<MoveToFolderDialog> {
  List<MailFolder> _folders = [];
  bool _loaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final folders = await widget.loadFolders();
      if (!mounted) return;
      setState(() {
        _folders = folders;
        _loaded = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.moveTo),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 360,
        height: 420,
        child: BrowseListContent<MailFolder>(
          items: _folders,
          isLoading: !_loaded,
          failed: _failed,
          failedText: l10n.foldersLoadFailed,
          emptyText: l10n.noFolders,
          builder: (folders) => ListView(
            children: [
              for (final folder in folders)
                InkWell(
                  onTap: () => widget.onChosen(folder),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      24 + folder.depth * _indentPerLevel,
                      10,
                      24,
                      10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          folder.depth == 0
                              ? Icons.folder_outlined
                              : Icons.subdirectory_arrow_right,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            folder.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: widget.onCancel, child: Text(l10n.cancel)),
      ],
    );
  }
}
