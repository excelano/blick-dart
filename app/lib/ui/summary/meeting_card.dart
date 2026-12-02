// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import '../brand.dart';
import '../format.dart';
import 'meeting_menu.dart';
import 'meeting_time_label.dart';
import 'menu_support.dart';
import 'rsvp_buttons.dart';
import 'summary_theme.dart';

/// The next or in-progress meeting: time, subject, countdown, then the
/// conflict warning and the RSVP row or response pill. The calendar icon and
/// countdown turn orange once the meeting starts within three minutes or has
/// started. [now] drives the countdown, so the caller rebuilds on its tick.
class MeetingCard extends StatelessWidget {
  const MeetingCard({
    super.key,
    required this.meeting,
    required this.now,
    required this.onJoin,
    required this.onRsvp,
    required this.onConflictTap,
    required this.onAction,
    this.solarClock,
    this.accountLabel,
  });

  final Meeting meeting;
  final DateTime now;
  final SolarClock? solarClock;

  /// The owning account's short name, shown while viewing all accounts.
  final String? accountLabel;
  final VoidCallback onJoin;
  final ValueChanged<MeetingResponse> onRsvp;
  final VoidCallback onConflictTap;
  final ValueChanged<MeetingAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final live = meetingIsLive(meeting.start, referenceDate: now);
    final accent = live ? Brand.warning : context.accentColor;
    final actions = meetingActionsFor(meeting);
    final status = meeting.responseStatus;
    final responseText = responseLabel(l10n, status);

    final lead = meetingInProgress(meeting.start, referenceDate: now)
        ? l10n.currentMeeting
        : l10n.nextMeeting;
    final semanticLabel = [
      lead,
      meeting.subject,
      spokenCountdown(meeting.start, referenceDate: now, clock: solarClock),
      if (meeting.organizer.isNotEmpty)
        l10n.meetingWithOrganizer(meeting.organizer),
    ].join(', ');

    return ContextMenuRegion<MeetingAction>(
      entries: meetingMenuEntries(l10n, actions),
      onSelected: onAction,
      child: Material(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              label: semanticLabel,
              child: InkWell(
                onTap: onJoin,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 10),
                        child: Icon(
                          Icons.calendar_today,
                          size: 18,
                          color: accent,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MeetingTimeLabel(
                              start: meeting.start,
                              end: meeting.end,
                              solarClock: solarClock,
                              color: context.mutedColor,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              meeting.subject,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleMedium?.copyWith(
                                color: context.strongTextColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 12,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  meetingCountdown(
                                    meeting.start,
                                    referenceDate: now,
                                    clock: solarClock,
                                  ),
                                  style: text.bodyMedium?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (meeting.organizer.isNotEmpty)
                                  Text(
                                    l10n.meetingWithOrganizer(
                                      meeting.organizer,
                                    ),
                                    style: text.bodyMedium?.copyWith(
                                      color: context.mutedColor,
                                    ),
                                  ),
                                if (accountLabel case final label?)
                                  AccountTag(label: label),
                              ],
                            ),
                          ],
                        ),
                      ),
                      MeetingMenuButton(actions: actions, onSelected: onAction),
                    ],
                  ),
                ),
              ),
            ),
            if (meeting.hasConflict)
              InkWell(
                onTap: onConflictTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: Brand.warning,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l10n.overlapsAnotherMeeting,
                        style: text.bodySmall?.copyWith(color: Brand.warning),
                      ),
                    ],
                  ),
                ),
              ),
            if (status == MeetingResponse.notResponded)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: RsvpRow(onRsvp: onRsvp),
              )
            else if (responseText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: RespondedPill(label: responseText, filled: true),
              ),
          ],
        ),
      ),
    );
  }
}
