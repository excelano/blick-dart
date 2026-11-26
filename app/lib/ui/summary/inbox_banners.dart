// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import 'summary_theme.dart';

/// The floating error/info banner and undo banner, stacked at the bottom of a
/// screen. A null [message] or [undoSummary] hides that banner.
class InboxBanners extends StatelessWidget {
  const InboxBanners({
    super.key,
    this.message,
    this.isError = false,
    this.onDismissMessage,
    this.undoSummary,
    this.onUndo,
    this.onDismissUndo,
  });

  final String? message;
  final bool isError;
  final VoidCallback? onDismissMessage;
  final String? undoSummary;
  final VoidCallback? onUndo;
  final VoidCallback? onDismissUndo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message case final message?)
          _Banner(
            icon: isError ? Icons.warning_amber_rounded : Icons.info_outline,
            iconColor: isError ? Brand.warning : context.accentColor,
            text: message,
            dismissTooltip: isError ? l10n.dismissError : l10n.dismissMessage,
            onDismiss: onDismissMessage,
          ),
        if (undoSummary case final summary?)
          _Banner(
            text: summary,
            dismissTooltip: l10n.dismissUndo,
            onDismiss: onDismissUndo,
            action: TextButton(onPressed: onUndo, child: Text(l10n.undo)),
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.text,
    required this.dismissTooltip,
    required this.onDismiss,
    this.icon,
    this.iconColor,
    this.action,
  });

  final String text;
  final IconData? icon;
  final Color? iconColor;
  final Widget? action;
  final String dismissTooltip;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Material(
        elevation: 4,
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.only(left: 14, right: 4),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(text),
                ),
              ),
              ?action,
              IconButton(
                tooltip: dismissTooltip,
                iconSize: 16,
                color: context.mutedColor,
                onPressed: onDismiss,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
