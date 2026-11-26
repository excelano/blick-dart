// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Edits the Teams status message, the text shown under the user's name.
class StatusMessageDialog extends StatefulWidget {
  const StatusMessageDialog({
    super.key,
    required this.initialMessage,
    required this.onSave,
    required this.onClear,
  });

  final String initialMessage;
  final ValueChanged<String> onSave;
  final VoidCallback onClear;

  @override
  State<StatusMessageDialog> createState() => _StatusMessageDialogState();
}

class _StatusMessageDialogState extends State<StatusMessageDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialMessage,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close(VoidCallback action) {
    action();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.customMessageTitle),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: l10n.customMessageLabel,
            helperText: l10n.customMessageHelp,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: widget.initialMessage.isEmpty
              ? null
              : () => _close(widget.onClear),
          child: Text(l10n.clear),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _controller.text == widget.initialMessage
              ? null
              : () => _close(() => widget.onSave(_controller.text)),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

Future<void> showStatusMessageDialog(
  BuildContext context, {
  required String initialMessage,
  required ValueChanged<String> onSave,
  required VoidCallback onClear,
}) => showDialog<void>(
  context: context,
  builder: (_) => StatusMessageDialog(
    initialMessage: initialMessage,
    onSave: onSave,
    onClear: onClear,
  ),
);
