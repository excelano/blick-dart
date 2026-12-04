// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'summary_theme.dart';

/// One capsule of the Accept / Maybe / Decline row. A null [label] makes it
/// icon-only; [outlineColor] switches from a filled capsule to an outlined one.
class RsvpButton extends StatelessWidget {
  const RsvpButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.label,
    this.isCurrentResponse = false,
    this.outlineColor,
    this.showIcon = true,
  });

  final IconData icon;
  final bool showIcon;
  final String semanticLabel;
  final String? label;
  final bool isCurrentResponse;
  final Color? outlineColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = context.accentColor;
    final fill = isCurrentResponse
        ? accent.withValues(alpha: 0.25)
        : outlineColor == null
        ? Theme.of(context).colorScheme.surfaceContainerHighest
        : Colors.transparent;
    final textStyle = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: fill,
        shape: StadiumBorder(
          side: outlineColor == null
              ? BorderSide.none
              : BorderSide(color: outlineColor!),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showIcon || label == null)
                  Icon(icon, size: 16, color: context.strongTextColor),
                if (label case final label?) ...[
                  if (showIcon) const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle?.copyWith(
                        color: context.strongTextColor,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _iconsFromWidth = 300.0;

/// Accept, Maybe and Decline side by side, with the current response
/// highlighted when [currentResponse] is set.
class RsvpRow extends StatelessWidget {
  const RsvpRow({
    super.key,
    required this.onRsvp,
    this.outlineColor,
    this.compactDecline = false,
    this.currentResponse,
  });

  final ValueChanged<MeetingResponse> onRsvp;
  final Color? outlineColor;
  final bool compactDecline;
  final MeetingResponse? currentResponse;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buttons(context, showIcons: constraints.maxWidth >= _iconsFromWidth),
  );

  Widget _buttons(BuildContext context, {required bool showIcons}) {
    final l10n = AppLocalizations.of(context);
    Widget button(
      MeetingResponse response,
      IconData icon,
      String label, {
      bool showLabel = true,
    }) => Expanded(
      child: RsvpButton(
        icon: icon,
        label: showLabel ? label : null,
        semanticLabel: label,
        isCurrentResponse: currentResponse == response,
        outlineColor: outlineColor,
        showIcon: showIcons,
        onPressed: () => onRsvp(response),
      ),
    );
    return Row(
      children: [
        button(MeetingResponse.accepted, Icons.check, l10n.rsvpAccept),
        const SizedBox(width: 8),
        button(
          MeetingResponse.tentativelyAccepted,
          Icons.question_mark,
          l10n.rsvpMaybe,
        ),
        const SizedBox(width: 8),
        button(
          MeetingResponse.declined,
          Icons.close,
          l10n.rsvpDecline,
          showLabel: !compactDecline,
        ),
      ],
    );
  }
}

/// A non-interactive capsule naming a meeting's response state.
class RespondedPill extends StatelessWidget {
  const RespondedPill({
    super.key,
    required this.label,
    this.filled = false,
    this.outlineColor,
    this.textColor,
  });

  final String label;

  /// Filled with the elevated surface color (for use on cards) instead of outlined.
  final bool filled;
  final Color? outlineColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final muted = context.mutedColor;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: filled
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : null,
        shape: StadiumBorder(
          side: filled
              ? BorderSide.none
              : BorderSide(color: outlineColor ?? muted),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: textColor ?? muted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
