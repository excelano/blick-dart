// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/app_controller.dart';
import '../format.dart';
import '../preview/chat_preview.dart';
import '../preview/email_preview.dart';
import 'email_menu.dart';
import 'meeting_card.dart';
import 'rsvp_buttons.dart';
import 'selection.dart';
import 'summary_actions.dart';
import 'summary_theme.dart';

/// The right-hand pane of the wide layout: the selected message or meeting,
/// or a hint to pick one.
class DetailPane extends StatelessWidget {
  const DetailPane({
    super.key,
    required this.selection,
    required this.actions,
    required this.onClose,
    required this.onDone,
  });

  final Selection? selection;
  final SummaryActions actions;
  final VoidCallback onClose;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final selection = this.selection;
    final l10n = AppLocalizations.of(context);
    if (selection == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.drafts_outlined, size: 40, color: context.mutedColor),
            const SizedBox(height: 12),
            Text(
              l10n.selectMessage,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: context.mutedColor),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.keyboardHint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.mutedColor),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: l10n.close,
            icon: const Icon(Icons.close),
            onPressed: onClose,
          ),
        ),
        Expanded(
          child: DetailContent(
            key: ValueKey(selection.key),
            selection: selection,
            actions: actions,
            onDone: onDone,
          ),
        ),
      ],
    );
  }
}

/// A preview opened over the summary when the window is too narrow for the
/// pane. It closes when the workday shown changes to one its item does not
/// belong to, as the pane clears.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({
    super.key,
    required this.selection,
    required this.actions,
    required this.onClose,
    required this.onDone,
  });

  final Selection selection;
  final SummaryActions actions;
  final VoidCallback onClose;
  final VoidCallback onDone;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  AppController get _controller => widget.actions.controller;

  Workday? _workday;

  @override
  void initState() {
    super.initState();
    _workday = _controller.workday;
    _controller.addListener(_followWorkday);
  }

  @override
  void dispose() {
    _controller.removeListener(_followWorkday);
    super.dispose();
  }

  void _followWorkday() {
    final workday = _controller.workday;
    if (identical(workday, _workday)) return;
    _workday = workday;
    final stays = workday != null && widget.selection.belongsTo(workday);
    if (!stays && (ModalRoute.of(context)?.isActive ?? false)) {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        tooltip: AppLocalizations.of(context).close,
        icon: const Icon(Icons.close),
        onPressed: widget.onClose,
      ),
    ),
    body: DetailContent(
      selection: widget.selection.refreshed(_controller.workday!),
      actions: widget.actions,
      onDone: widget.onDone,
    ),
  );
}

/// The email, chat or meeting behind [selection], wired to the inbox.
/// [onDone] moves on from it, after an action that takes the item away or
/// keeps it unread.
class DetailContent extends StatelessWidget {
  const DetailContent({
    super.key,
    required this.selection,
    required this.actions,
    required this.onDone,
  });

  final Selection selection;
  final SummaryActions actions;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final controller = actions.controller;
    final workday = controller.workday!;
    final now = controller.clock.value;
    final solarClock = controller.solarClock;
    return switch (selection) {
      EmailSelection(:final email) => EmailPreview(
        email: email,
        loadContent: () => actions.loadEmail(email),
        userAddress: actions.userMailFor(email),
        now: now,
        solarClock: solarClock,
        matchingMeeting: email.isInvite ? workday.meetingMatching(email) : null,
        reminder: workday.reminders[email.id],
        onMarkUnread: () {
          actions.emailAction(context, email, EmailAction.markUnread);
          onDone();
        },
        onReply: () => actions.replyToEmail(context, email),
        onForward: () => actions.forwardEmail(context, email),
        onArchive: () => actions.emailAction(
          context,
          email,
          EmailAction.archive,
          onDisposed: onDone,
        ),
        onMove: () =>
            unawaited(actions.moveEmail(context, email, onMoved: onDone)),
        onDelete: () => actions.emailAction(
          context,
          email,
          EmailAction.delete,
          onDisposed: onDone,
        ),
        onRemind: (at) => actions.remind(email, at),
        onCancelReminder: () =>
            actions.emailAction(context, email, EmailAction.cancelReminder),
        onOpenAttachment: (attachment) =>
            actions.openAttachment(email, attachment),
        onSaveAttachment: (attachment) =>
            actions.saveAttachment(email, attachment),
        onOpenLink: actions.openLink,
        onRsvp: (response) {
          actions.respondToInvite(email, response);
          onDone();
        },
        onConflictTap: () {
          final meeting = workday.meetingMatching(email);
          if (meeting != null) actions.resolveConflict(context, meeting);
        },
      ),
      ChatSelection(:final chat) => ChatPreview(
        chat: chat,
        loadThread: () => actions.loadChat(chat),
        now: now,
        solarClock: solarClock,
        onReply: () => actions.replyToChat(context, chat),
        onMarkUnread: () {
          unawaited(controller.run((workday) => workday.markChatUnread(chat)));
          onDone();
        },
        onOpenInTeams: () => actions.openInTeams(chat),
      ),
      MeetingSelection(:final meeting) => _MeetingDetail(
        meeting: meeting,
        now: now,
        solarClock: solarClock,
        actions: actions,
      ),
    };
  }
}

class _MeetingDetail extends StatelessWidget {
  const _MeetingDetail({
    required this.meeting,
    required this.now,
    required this.solarClock,
    required this.actions,
  });

  final Meeting meeting;
  final DateTime now;
  final SolarClock? solarClock;
  final SummaryActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final status = meeting.responseStatus;
    final overlapping = actions.overlapping(meeting);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        MeetingCard(
          meeting: meeting,
          now: now,
          solarClock: solarClock,
          accountLabel: actions.tagFor(
            actions.controller.workday?.accountIdOfMeeting(meeting.id),
          ),
          onJoin: () => actions.join(meeting),
          onRsvp: (response) => actions.respond(meeting, response),
          onConflictTap: () => actions.resolveConflict(context, meeting),
          onAction: (action) => actions.meetingAction(context, meeting, action),
        ),
        const SizedBox(height: 16),
        Text(
          formatMeetingTimeRange(
            meeting.start,
            meeting.end,
            now: now,
            isAllDay: meeting.isAllDay,
          ),
          style: text.bodyMedium,
        ),
        if (meeting.organizerEmail case final organizer?
            when organizer.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            l10n.organizerLabel(organizer),
            style: text.bodyMedium?.copyWith(color: context.mutedColor),
          ),
        ],
        if (meeting.joinUrl != null) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => actions.join(meeting),
              icon: const Icon(Icons.videocam_outlined),
              label: Text(l10n.joinMeeting),
            ),
          ),
        ],
        if (status.canRsvp && status != MeetingResponse.notResponded) ...[
          const SizedBox(height: 16),
          RsvpRow(
            currentResponse: status,
            onRsvp: (response) => actions.respond(meeting, response),
          ),
        ],
        const SizedBox(height: 24),
        Text(
          l10n.overlappingMeetings,
          style: text.titleSmall?.copyWith(color: context.mutedColor),
        ),
        const SizedBox(height: 8),
        if (overlapping.isEmpty)
          Text(
            l10n.noOverlaps,
            style: text.bodyMedium?.copyWith(color: context.mutedColor),
          )
        else
          for (final other in overlapping)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.warning_amber_rounded),
              title: Text(other.subject),
              subtitle: Text(
                meetingTimeText(
                  other.start,
                  other.end,
                  clock: solarClock,
                ).primary,
              ),
              onTap: () => actions.resolveConflict(context, meeting),
            ),
      ],
    );
  }
}
