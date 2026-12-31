// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../lists/browse_list_support.dart';
import '../summary/later_meeting_row.dart';
import '../summary/meeting_menu.dart';
import '../summary/summary_theme.dart';

/// One calendar day of the agenda, identified by its date at UTC midnight.
class AgendaDay {
  const AgendaDay(this.date, this.meetings);

  final DateTime date;
  final List<Meeting> meetings;
}

/// The calendar day of [instant] on the local wall clock, at UTC midnight.
DateTime _utcDay(DateTime instant) {
  final wall = wallClockOf(instant);
  return DateTime.utc(wall.year, wall.month, wall.day);
}

/// The meetings on the [dayCount] calendar days from the day of [now], in
/// start order, each listed on every day it covers. A meeting ending at
/// midnight does not cover the day it ends on. Days with no meeting are
/// omitted.
List<AgendaDay> groupAgenda(
  List<Meeting> meetings,
  DateTime now, {
  int dayCount = Inbox.agendaDayCount,
}) {
  final today = _utcDay(now);
  final byDay = <DateTime, List<Meeting>>{};
  for (final meeting in meetings) {
    final first = _utcDay(meeting.start);
    final end = _utcDay(meeting.end.subtract(const Duration(microseconds: 1)));
    final last = end.isBefore(first) ? first : end;
    for (var offset = 0; offset < dayCount; offset++) {
      final day = today.add(Duration(days: offset));
      if (day.isBefore(first) || day.isAfter(last)) continue;
      byDay.putIfAbsent(day, () => []).add(meeting);
    }
  }
  return [
    for (final day in byDay.keys.toList()..sort())
      AgendaDay(day, byDay[day]!..sort((a, b) => a.start.compareTo(b.start))),
  ];
}

class AgendaView extends StatelessWidget {
  const AgendaView({
    super.key,
    required this.meetings,
    required this.now,
    required this.conflictIds,
    required this.onRespond,
    required this.onResolveConflict,
    required this.onMeetingAction,
    required this.onOpenMeeting,
    required this.onNewMeeting,
    required this.onClose,
    this.isLoading = false,
    this.failed = false,
    this.solarClock,
    this.accountLabelFor,
  });

  final List<Meeting> meetings;
  final DateTime now;
  final Set<String> conflictIds;
  final bool isLoading;
  final bool failed;
  final SolarClock? solarClock;

  /// The short name of the account a meeting belongs to, for its tag while
  /// viewing all accounts.
  final String? Function(Meeting meeting)? accountLabelFor;
  final void Function(Meeting meeting, MeetingResponse response) onRespond;
  final ValueChanged<Meeting> onResolveConflict;

  /// Receives the menu actions the agenda does not handle itself: copying the
  /// join link or organizer address, and delete.
  final void Function(Meeting meeting, MeetingAction action) onMeetingAction;
  final ValueChanged<Meeting> onOpenMeeting;
  final VoidCallback onNewMeeting;
  final VoidCallback onClose;

  String _dayTitle(AppLocalizations l10n, AgendaDay day) {
    final today = _utcDay(now);
    return switch (day.date.difference(today).inDays) {
      0 => l10n.today,
      1 => l10n.tomorrow,
      _ => DateFormat('EEEE, MMM d').format(day.date),
    };
  }

  void _handle(Meeting meeting, MeetingAction action) {
    switch (action) {
      case MeetingAction.accept:
        onRespond(meeting, MeetingResponse.accepted);
      case MeetingAction.tentative:
        onRespond(meeting, MeetingResponse.tentativelyAccepted);
      case MeetingAction.decline:
        onRespond(meeting, MeetingResponse.declined);
      case MeetingAction.resolveConflict:
        onResolveConflict(meeting);
      case MeetingAction.copyJoinLink ||
          MeetingAction.copyOrganizerEmail ||
          MeetingAction.delete:
        onMeetingAction(meeting, action);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BrowseScaffold(
      title: l10n.agenda,
      onClose: onClose,
      actions: [
        IconButton(
          tooltip: l10n.newMeeting,
          icon: const Icon(Icons.add),
          onPressed: onNewMeeting,
        ),
      ],
      body: BrowseListContent<AgendaDay>(
        items: groupAgenda(meetings, now),
        isLoading: isLoading,
        failed: failed,
        failedText: l10n.agendaLoadFailed,
        emptyText: l10n.agendaEmpty(Inbox.agendaDayCount),
        builder: (days) => ListView(
          children: [
            for (final day in days) ...[
              _DayHeader(
                title: _dayTitle(l10n, day),
                count: day.meetings.length,
              ),
              for (final meeting in day.meetings)
                LaterMeetingRow(
                  meeting: meeting.copyWith(
                    hasConflict: conflictIds.contains(meeting.id),
                  ),
                  now: now,
                  solarClock: solarClock,
                  isPast: !meeting.end.isAfter(now),
                  accountLabel: accountLabelFor?.call(meeting),
                  onJoin: () => onOpenMeeting(meeting),
                  onConflictTap: () => onResolveConflict(meeting),
                  onAction: (action) => _handle(meeting, action),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 4),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: style?.copyWith(color: context.mutedColor),
          ),
          const SizedBox(width: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: context.cardColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: Text(
                '$count',
                style: style?.copyWith(color: context.accentColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
