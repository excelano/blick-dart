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
const _stackBelowWidth = 440.0;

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
    final live =
        !isPast &&
        !meeting.isAllDay &&
        meetingIsLive(meeting.start, referenceDate: now);
    final accent = live ? Brand.warning : context.accentColor;
    final needsReply =
        !isPast && meeting.responseStatus == MeetingResponse.notResponded;
    final actions = meetingActionsFor(meeting);
    final semanticLabel = [
      meeting.isAllDay
          ? l10n.allDay
          : meetingTimeSpeech(meeting.start, meeting.end, clock: solarClock),
      meeting.subject,
      if (needsReply) l10n.needsReply,
    ].join(', ');

    final time = meeting.isAllDay
        ? Text(
            l10n.allDay,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: accent, fontWeight: FontWeight.w600),
          )
        : MeetingTimeLabel(
            start: meeting.start,
            end: meeting.end,
            solarClock: solarClock,
            color: accent,
          );
    final subject = Text(
      meeting.subject,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: context.strongTextColor),
    );
    final tag = switch (accountLabel) {
      final label? => AccountTag(label: label),
      null => null,
    };
    final pill = needsReply
        ? RespondedPill(
            label: l10n.needsReply,
            outlineColor: context.accentColor,
            textColor: context.accentColor,
          )
        : null;

    Widget tappable(Widget child) => Semantics(
      button: meeting.joinUrl != null,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: meeting.joinUrl == null ? null : onJoin,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          child: child,
        ),
      ),
    );

    final icon = Icon(Icons.calendar_today, size: 16, color: accent);
    final trailing = [
      if (meeting.hasConflict)
        IconButton(
          tooltip: l10n.overlapsAnotherMeeting,
          iconSize: 16,
          visualDensity: VisualDensity.compact,
          onPressed: onConflictTap,
          icon: const Icon(Icons.warning_amber_rounded, color: Brand.warning),
        ),
      MeetingMenuButton(actions: actions, onSelected: onAction),
      const SizedBox(width: 6),
    ];

    return ContextMenuRegion<MeetingAction>(
      entries: meetingMenuEntries(l10n, actions),
      onSelected: onAction,
      child: Opacity(
        opacity: isPast ? 0.45 : 1,
        child: LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth < _stackBelowWidth
              ? Row(
                  children: [
                    Expanded(
                      child: tappable(
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: icon,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [time, ?tag, ?pill],
                                  ),
                                  const SizedBox(height: 2),
                                  subject,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ...trailing,
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: tappable(
                        Row(
                          children: [
                            icon,
                            const SizedBox(width: 10),
                            Flexible(child: time),
                            const SizedBox(width: 12),
                            Expanded(child: subject),
                            if (tag != null) ...[const SizedBox(width: 6), tag],
                          ],
                        ),
                      ),
                    ),
                    ?pill,
                    ...trailing,
                  ],
                ),
        ),
      ),
    );
  }
}
