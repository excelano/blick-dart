// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import '../brand.dart';
import '../format.dart';
import 'email_menu.dart';
import 'menu_support.dart';
import 'reminder_menu.dart';
import 'rsvp_buttons.dart';
import 'summary_theme.dart';

/// One unread-mail row. Unread mail is bold with an accent envelope. Hovering
/// reveals reminder, mark read and flag buttons; the same actions, plus
/// filing and starring, are in the right-click and "more" menu.
///
/// An invitation shows its meeting time; [matchingMeeting] is the calendar
/// event it refers to, which adds the RSVP buttons, the response pill and the
/// conflict triangle, and is null when the event is gone ("Removed").
class EmailRow extends StatefulWidget {
  const EmailRow({
    super.key,
    required this.email,
    required this.now,
    required this.onTap,
    required this.onRsvp,
    required this.onConflictTap,
    required this.onAction,
    required this.onRemind,
    this.solarClock,
    this.isStarred = false,
    this.reminder,
    this.matchingMeeting,
    this.senderUnreadCount = 1,
    this.subjectUnreadCount = 1,
    this.accountLabel,
  });

  final Email email;
  final DateTime now;
  final SolarClock? solarClock;
  final bool isStarred;
  final DateTime? reminder;
  final Meeting? matchingMeeting;

  /// Unread messages in the summary from this sender, and with this
  /// normalized subject; the bulk entries appear when a count exceeds one.
  final int senderUnreadCount;
  final int subjectUnreadCount;

  /// The owning account's short name, shown while viewing all accounts.
  final String? accountLabel;
  final VoidCallback onTap;
  final ValueChanged<MeetingResponse> onRsvp;
  final VoidCallback onConflictTap;
  final ValueChanged<EmailAction> onAction;
  final void Function(ReminderPreset preset, DateTime at) onRemind;

  @override
  State<EmailRow> createState() => _EmailRowState();
}

class _EmailRowState extends State<EmailRow> {
  bool _hovered = false;

  void _choose(Object choice) {
    switch (choice) {
      case EmailAction():
        widget.onAction(choice);
      case ReminderPreset():
        widget.onRemind(choice, choice.date(from: widget.now)!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final email = widget.email;
    final meeting = widget.matchingMeeting;
    final muted = context.mutedColor;
    final unread = !email.isRead;

    final entries = _menuEntries(l10n);

    final invite =
        email.isInvite &&
        email.meetingStart != null &&
        email.meetingEnd != null;
    final showsRsvp = meeting?.responseStatus == MeetingResponse.notResponded;
    final semanticLabel =
        '${email.isInvite
                    ? l10n.meetingInvitation
                    : email.isFlagged
                    ? l10n.flaggedEmail
                    : ''} '
                '${email.from}: ${email.subject}'
            .trim();

    return ContextMenuRegion<Object>(
      entries: entries,
      onSelected: _choose,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              label: semanticLabel,
              child: InkWell(
                onTap: widget.onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 10),
                        child: Icon(
                          unread ? Icons.mail_outline : Icons.drafts_outlined,
                          size: 18,
                          color: unread ? context.accentColor : muted,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _header(context, l10n, text, entries),
                            _subjectLine(context, l10n, meeting),
                            if (email.preview.isNotEmpty)
                              Text(
                                email.preview,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (invite)
              Padding(
                padding: EdgeInsets.fromLTRB(42, 0, 14, showsRsvp ? 8 : 10),
                child: _meetingInfo(context, l10n, meeting),
              ),
            if (invite && showsRsvp)
              Padding(
                padding: const EdgeInsets.fromLTRB(42, 0, 14, 10),
                child: RsvpRow(onRsvp: widget.onRsvp, outlineColor: muted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(
    BuildContext context,
    AppLocalizations l10n,
    TextTheme text,
    List<MenuEntry<Object>> entries,
  ) {
    final email = widget.email;
    final muted = context.mutedColor;
    final unread = !email.isRead;
    Widget badge(IconData icon, Color color, String label) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: label,
        child: Icon(icon, size: 14, color: color),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  email.from,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                    color: unread ? context.strongTextColor : muted,
                  ),
                ),
              ),
              if (widget.isStarred)
                badge(Icons.star, context.accentColor, l10n.starredSender),
              if (email.isFlagged)
                badge(Icons.flag, Brand.warning, l10n.flaggedEmail),
              if (widget.reminder != null)
                badge(
                  Icons.notifications_active,
                  context.accentColor,
                  l10n.reminderSet,
                ),
              if (widget.accountLabel case final label?) ...[
                const SizedBox(width: 6),
                AccountTag(label: label),
              ],
            ],
          ),
        ),
        if (_hovered) ...[
          ReminderMenuButton(
            now: widget.now,
            reminder: widget.reminder,
            onRemind: widget.onRemind,
            onCancel: () => widget.onAction(EmailAction.cancelReminder),
          ),
          _hoverButton(
            email.isRead ? l10n.emailMarkUnread : l10n.emailMarkRead,
            email.isRead
                ? Icons.mark_email_unread_outlined
                : Icons.drafts_outlined,
            email.isRead ? EmailAction.markUnread : EmailAction.markRead,
          ),
          _hoverButton(
            email.isFlagged ? l10n.emailUnflag : l10n.emailFlag,
            email.isFlagged ? Icons.flag : Icons.flag_outlined,
            email.isFlagged ? EmailAction.unflag : EmailAction.flag,
          ),
        ],
        Text(
          relativeTime(
            email.received,
            now: widget.now,
            clock: widget.solarClock,
          ),
          style: text.bodySmall?.copyWith(color: muted),
        ),
        MoreMenuButton<Object>(
          tooltip: l10n.moreActions,
          entries: entries,
          onSelected: _choose,
        ),
      ],
    );
  }

  List<MenuEntry<Object>> _menuEntries(AppLocalizations l10n) => [
    ...emailMenuEntries(
      l10n,
      emailActionsFor(
        widget.email,
        isStarred: widget.isStarred,
        hasReminder: widget.reminder != null,
        senderUnreadCount: widget.senderUnreadCount,
        subjectUnreadCount: widget.subjectUnreadCount,
      ),
      senderUnreadCount: widget.senderUnreadCount,
      subjectUnreadCount: widget.subjectUnreadCount,
    ),
    const MenuSeparator<Object>(),
    ...reminderMenuEntries(
      l10n,
      now: widget.now,
      hasReminder: widget.reminder != null,
    ),
  ];

  Widget _hoverButton(String tooltip, IconData icon, EmailAction action) =>
      IconButton(
        tooltip: tooltip,
        iconSize: 16,
        visualDensity: VisualDensity.compact,
        color: context.mutedColor,
        onPressed: () => widget.onAction(action),
        icon: Icon(icon),
      );

  Widget _subjectLine(
    BuildContext context,
    AppLocalizations l10n,
    Meeting? meeting,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          widget.email.subject,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.strongTextColor),
        ),
      ),
      if (meeting?.hasConflict ?? false)
        IconButton(
          tooltip: l10n.overlapsAnotherMeeting,
          iconSize: 16,
          visualDensity: VisualDensity.compact,
          onPressed: widget.onConflictTap,
          icon: const Icon(Icons.warning_amber_rounded, color: Brand.warning),
        ),
    ],
  );

  Widget _meetingInfo(
    BuildContext context,
    AppLocalizations l10n,
    Meeting? meeting,
  ) {
    final muted = context.mutedColor;
    final label = meeting == null
        ? l10n.removed
        : responseLabel(l10n, meeting.responseStatus);
    return Row(
      children: [
        Icon(Icons.calendar_today, size: 13, color: muted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            formatMeetingTimeRange(
              widget.email.meetingStart!,
              widget.email.meetingEnd!,
              now: widget.now,
              isAllDay: widget.email.meetingIsAllDay,
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: muted),
          ),
        ),
        if (label != null) RespondedPill(label: label),
      ],
    );
  }
}
