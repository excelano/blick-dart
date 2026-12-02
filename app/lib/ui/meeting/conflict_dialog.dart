// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import '../format.dart';
import '../summary/rsvp_buttons.dart';
import '../summary/summary_theme.dart';

Future<void> showConflictDialog(
  BuildContext context, {
  required List<Meeting> meetings,
  required void Function(Meeting meeting, MeetingResponse response) onRespond,
  required ValueChanged<Meeting> onDelete,
  String? Function(Meeting meeting)? accountLabelFor,
}) => showDialog<void>(
  context: context,
  builder: (context) => ConflictDialog(
    meetings: meetings,
    onRespond: onRespond,
    onDelete: onDelete,
    accountLabelFor: accountLabelFor,
    onClose: () => Navigator.of(context).pop(),
  ),
);

/// The overlapping [meetings], each with the means to answer or delete it.
/// A meeting leaves the list once declined or deleted.
class ConflictDialog extends StatefulWidget {
  const ConflictDialog({
    super.key,
    required this.meetings,
    required this.onRespond,
    required this.onDelete,
    required this.onClose,
    this.accountLabelFor,
  });

  final List<Meeting> meetings;

  /// The short name of the account a meeting belongs to, for its tag while
  /// viewing all accounts.
  final String? Function(Meeting meeting)? accountLabelFor;
  final void Function(Meeting meeting, MeetingResponse response) onRespond;
  final ValueChanged<Meeting> onDelete;
  final VoidCallback onClose;

  @override
  State<ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<ConflictDialog> {
  late List<Meeting> _meetings = [
    for (final meeting in widget.meetings)
      if (meeting.responseStatus != MeetingResponse.declined) meeting,
  ];

  void _respond(Meeting meeting, MeetingResponse response) {
    setState(() {
      _meetings = [
        for (final m in _meetings)
          if (m.id != meeting.id)
            m
          else if (response != MeetingResponse.declined)
            m.copyWith(responseStatus: response),
      ];
    });
    widget.onRespond(meeting, response);
  }

  void _delete(Meeting meeting) {
    setState(
      () => _meetings = [
        for (final m in _meetings)
          if (m.id != meeting.id) m,
      ],
    );
    widget.onDelete(meeting);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.overlappingMeetings),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.overlapExplanation,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: context.mutedColor),
              ),
              for (final meeting in _meetings) ...[
                const SizedBox(height: 12),
                _ConflictMeetingCard(
                  meeting: meeting,
                  accountLabel: widget.accountLabelFor?.call(meeting),
                  onRespond: (response) => _respond(meeting, response),
                  onDelete: () => _delete(meeting),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: widget.onClose, child: Text(l10n.done))],
    );
  }
}

class _ConflictMeetingCard extends StatelessWidget {
  const _ConflictMeetingCard({
    required this.meeting,
    required this.accountLabel,
    required this.onRespond,
    required this.onDelete,
  });

  final Meeting meeting;
  final String? accountLabel;
  final ValueChanged<MeetingResponse> onRespond;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final canRsvp = meeting.responseStatus.canRsvp;
    final answered = responseLabel(l10n, meeting.responseStatus);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    meeting.subject,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
                ),
                if (accountLabel case final label?) ...[
                  const SizedBox(width: 8),
                  AccountTag(label: label),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${formatTimeOfDay(meeting.start)} – '
              '${formatTimeOfDay(meeting.end)}',
              style: text.bodyMedium?.copyWith(color: context.accentColor),
            ),
            if (canRsvp && meeting.organizer.isNotEmpty)
              Text(
                l10n.meetingWithOrganizer(meeting.organizer),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: context.mutedColor),
              ),
            if (answered != null) ...[
              const SizedBox(height: 8),
              RespondedPill(label: answered, filled: true),
            ],
            const SizedBox(height: 10),
            if (canRsvp)
              RsvpRow(
                currentResponse: meeting.responseStatus,
                onRsvp: onRespond,
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.close, size: 16),
                  label: Text(l10n.meetingDelete),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
