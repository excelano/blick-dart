// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'menu_support.dart';

enum MeetingAction {
  resolveConflict,
  accept,
  tentative,
  decline,
  copyJoinLink,
  copyOrganizerEmail,
  delete,
}

/// The actions offered for [meeting]. Delete is left out while Decline is
/// available, since both take the meeting off the day.
Set<MeetingAction> meetingActionsFor(Meeting meeting) {
  final status = meeting.responseStatus;
  final canDecline = status.canRsvp && status != MeetingResponse.declined;
  final organizerEmail = meeting.organizerEmail;
  return {
    if (meeting.hasConflict) MeetingAction.resolveConflict,
    if (status.canRsvp && status != MeetingResponse.accepted)
      MeetingAction.accept,
    if (status.canRsvp && status != MeetingResponse.tentativelyAccepted)
      MeetingAction.tentative,
    if (canDecline) MeetingAction.decline,
    if (meeting.joinUrl != null) MeetingAction.copyJoinLink,
    if (status.canRsvp && organizerEmail != null && organizerEmail.isNotEmpty)
      MeetingAction.copyOrganizerEmail,
    if (!canDecline) MeetingAction.delete,
  };
}

List<MenuEntry<MeetingAction>> meetingMenuEntries(
  AppLocalizations l10n,
  Set<MeetingAction> actions,
) {
  MenuEntry<MeetingAction>? item(
    MeetingAction action,
    String label,
    IconData icon, {
    bool destructive = false,
  }) => actions.contains(action)
      ? MenuAction(
          value: action,
          label: label,
          icon: icon,
          destructive: destructive,
        )
      : null;

  return tidyMenu([
    ?item(
      MeetingAction.resolveConflict,
      l10n.meetingResolveConflict,
      Icons.warning_amber,
    ),
    const MenuSeparator(),
    ?item(MeetingAction.accept, l10n.rsvpAccept, Icons.check),
    ?item(MeetingAction.tentative, l10n.meetingTentative, Icons.question_mark),
    ?item(
      MeetingAction.decline,
      l10n.rsvpDecline,
      Icons.close,
      destructive: true,
    ),
    const MenuSeparator(),
    ?item(MeetingAction.copyJoinLink, l10n.meetingCopyJoinLink, Icons.copy),
    ?item(
      MeetingAction.copyOrganizerEmail,
      l10n.meetingCopyOrganizerEmail,
      Icons.copy,
    ),
    const MenuSeparator(),
    ?item(
      MeetingAction.delete,
      l10n.meetingDelete,
      Icons.delete_outline,
      destructive: true,
    ),
  ]);
}

/// The "more" button and right-click menu for a meeting.
class MeetingMenuButton extends StatelessWidget {
  const MeetingMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
  });

  final Set<MeetingAction> actions;
  final ValueChanged<MeetingAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MoreMenuButton<MeetingAction>(
      tooltip: l10n.moreActions,
      entries: meetingMenuEntries(l10n, actions),
      onSelected: onSelected,
    );
  }
}
