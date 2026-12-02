// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import '../brand.dart';
import 'meeting_menu.dart';
import 'meeting_time_label.dart';
import 'menu_support.dart';
import 'rsvp_buttons.dart';
import 'summary_theme.dart';

/// One compact meeting row: calendar icon, time, subject, a "Needs reply" pill
/// for an unanswered invitation and a conflict triangle. Tapping joins, but
/// only for a meeting that has a join link. [isPast] dims a meeting that has
/// ended, for the agenda.
class LaterMeetingRow extends StatelessWidget {
  const LaterMeetingRow({
    super.key,
    required this.meeting,
    required this.now,
    required this.onJoin,
    required this.onConflictTap,
    required this.onAction,
    this.solarClock,
    this.isPast = false,
    this.accountLabel,
  });

  final Meeting meeting;
  final DateTime now;
  final SolarClock? solarClock;
  final bool isPast;

  /// The owning account's short name, shown while viewing all accounts.
  final String? accountLabel;
  final VoidCallback onJoin;
  final VoidCallback onConflictTap;
  final ValueChanged<MeetingAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final live = !isPast && meetingIsLive(meeting.start, referenceDate: now);
    final accent = live ? Brand.warning : context.accentColor;
    final needsReply =
        !isPast && meeting.responseStatus == MeetingResponse.notResponded;
    final actions = meetingActionsFor(meeting);
    final semanticLabel = [
      meetingTimeSpeech(meeting.start, meeting.end, clock: solarClock),
      meeting.subject,
      if (needsReply) l10n.needsReply,
    ].join(', ');

    return ContextMenuRegion<MeetingAction>(
      entries: meetingMenuEntries(l10n, actions),
      onSelected: onAction,
      child: Opacity(
        opacity: isPast ? 0.45 : 1,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: meeting.joinUrl != null,
                label: semanticLabel,
                excludeSemantics: true,
                child: InkWell(
                  onTap: meeting.joinUrl == null ? null : onJoin,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today, size: 16, color: accent),
                        const SizedBox(width: 10),
                        Flexible(
                          child: MeetingTimeLabel(
                            start: meeting.start,
                            end: meeting.end,
                            solarClock: solarClock,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            meeting.subject,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: context.strongTextColor),
                          ),
                        ),
                        if (accountLabel case final label?) ...[
                          const SizedBox(width: 6),
                          AccountTag(label: label),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (needsReply)
              RespondedPill(
                label: l10n.needsReply,
                outlineColor: context.accentColor,
                textColor: context.accentColor,
              ),
            if (meeting.hasConflict)
              IconButton(
                tooltip: l10n.overlapsAnotherMeeting,
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                onPressed: onConflictTap,
                icon: const Icon(
                  Icons.warning_amber_rounded,
                  color: Brand.warning,
                ),
              ),
            MeetingMenuButton(actions: actions, onSelected: onAction),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
