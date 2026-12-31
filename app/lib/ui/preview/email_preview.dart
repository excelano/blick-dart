// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../format.dart';
import '../summary/email_menu.dart';
import '../summary/reminder_menu.dart';
import '../summary/rsvp_buttons.dart';
import '../summary/summary_theme.dart';
import 'attachment_list.dart';
import 'email_body_view.dart';
import 'recipients_line.dart';

/// One email opened for reading: header, body as text or HTML, attachments,
/// invite response and the action bar. The caller supplies the data and owns
/// every action; reading marks nothing.
class EmailPreview extends StatefulWidget {
  const EmailPreview({
    super.key,
    required this.email,
    required this.loadContent,
    required this.userAddress,
    required this.now,
    required this.onMarkUnread,
    required this.onReply,
    required this.onForward,
    required this.onArchive,
    required this.onMove,
    required this.onDelete,
    required this.onRemind,
    required this.onCancelReminder,
    required this.onOpenAttachment,
    required this.onSaveAttachment,
    required this.onOpenLink,
    required this.onRsvp,
    this.onConflictTap,
    this.matchingMeeting,
    this.reminder,
    this.solarClock,
  });

  final Email email;
  final Future<EmailContent> Function() loadContent;

  /// The signed-in user's address, left out of the "also to" line.
  final String userAddress;
  final DateTime now;
  final SolarClock? solarClock;

  /// For an invite: the calendar event it matches. Null shows "Removed".
  final Meeting? matchingMeeting;
  final ValueChanged<MeetingResponse> onRsvp;
  final VoidCallback? onConflictTap;

  final DateTime? reminder;
  final ValueChanged<DateTime> onRemind;
  final VoidCallback onCancelReminder;

  final VoidCallback onMarkUnread;
  final VoidCallback onReply;
  final VoidCallback onForward;
  final VoidCallback onArchive;
  final VoidCallback onMove;
  final VoidCallback onDelete;

  /// Fetches the bytes and opens or saves the file; a throw shows a one-line
  /// failure under the attachment list.
  final Future<void> Function(Attachment attachment) onOpenAttachment;
  final Future<void> Function(Attachment attachment) onSaveAttachment;
  final ValueChanged<Uri> onOpenLink;

  @override
  State<EmailPreview> createState() => _EmailPreviewState();
}

class _EmailPreviewState extends State<EmailPreview> {
  EmailContent? _content;
  ParsedBody? _parsed;
  bool _loadFailed = false;
  bool _showWebView = false;
  bool _loadImages = false;
  String? _busyAttachmentId;
  String? _attachmentError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EmailPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.email.id != widget.email.id) {
      setState(() {
        _content = null;
        _parsed = null;
        _loadFailed = false;
        _showWebView = false;
        _loadImages = false;
        _attachmentError = null;
      });
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.email.id;
    try {
      final content = await widget.loadContent();
      if (!mounted || widget.email.id != id) return;
      setState(() {
        _content = content;
        _parsed = content.parsed(
          options: const KlartextOptions(separateSignature: false),
        );
      });
    } catch (_) {
      if (!mounted || widget.email.id != id) return;
      setState(() => _loadFailed = true);
    }
  }

  Future<void> _runAttachment(
    Attachment attachment,
    Future<void> Function(Attachment) action,
  ) async {
    setState(() {
      _busyAttachmentId = attachment.id;
      _attachmentError = null;
    });
    final l10n = AppLocalizations.of(context);
    String? error;
    try {
      await action(attachment);
    } catch (_) {
      error = l10n.attachmentOpenFailed(
        attachment.filename ?? l10n.attachmentUnnamed,
      );
    }
    if (!mounted) return;
    setState(() {
      _busyAttachmentId = null;
      _attachmentError = error;
    });
  }

  bool get _hasHtml => _content?.html?.isNotEmpty ?? false;

  bool get _isInvite =>
      widget.email.isInvite &&
      widget.email.meetingStart != null &&
      widget.email.meetingEnd != null;

  void _onFiling(EmailAction action) => switch (action) {
    EmailAction.archive => widget.onArchive(),
    EmailAction.move => widget.onMove(),
    EmailAction.delete => widget.onDelete(),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final divider = Divider(height: 1, color: Theme.of(context).dividerColor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: _header(context),
        ),
        divider,
        if (_hasHtml) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: _modeBar(context),
          ),
          divider,
        ],
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isInvite) ...[
                  _meetingInfo(context),
                  const SizedBox(height: 12),
                ],
                _body(context),
              ],
            ),
          ),
        ),
        divider,
        ..._inviteResponse(context),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: _actionBar(context),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final email = widget.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          email.subject,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                email.from,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.accentColor,
                ),
              ),
            ),
            Text(
              relativeTime(
                email.received,
                now: widget.now,
                clock: widget.solarClock,
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.mutedColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        RecipientsLine(
          to: email.toRecipients,
          cc: email.ccRecipients,
          userAddress: widget.userAddress,
        ),
        if (_parsed case final parsed?) ...[
          EmailAttachmentList(
            attachments: parsed.attachments,
            busyId: _busyAttachmentId,
            onOpen: (a) => _runAttachment(a, widget.onOpenAttachment),
            onSave: (a) => _runAttachment(a, widget.onSaveAttachment),
          ),
          if (_attachmentError case final error?)
            Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ],
    );
  }

  Widget _modeBar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.mutedColor);
    return Row(
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _showWebView = !_showWebView),
          icon: Icon(_showWebView ? Icons.text_fields : Icons.public, size: 16),
          label: Text(
            _showWebView ? l10n.previewModeText : l10n.previewModeWebView,
          ),
        ),
        const Spacer(),
        if (_showWebView)
          if (_loadImages)
            Text(l10n.previewImagesLoaded, style: muted)
          else
            TextButton.icon(
              onPressed: () => setState(() => _loadImages = true),
              icon: const Icon(Icons.image_outlined, size: 16),
              label: Text(l10n.previewLoadImages),
            ),
      ],
    );
  }

  Widget _meetingInfo(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final meeting = widget.matchingMeeting;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.mutedColor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_today, size: 14, color: context.mutedColor),
            const SizedBox(width: 6),
            Text(
              formatMeetingTimeRange(
                widget.email.meetingStart!,
                widget.email.meetingEnd!,
                now: widget.now,
                isAllDay: widget.email.meetingIsAllDay,
              ),
              style: muted,
            ),
          ],
        ),
        if (meeting != null && meeting.hasConflict)
          InkWell(
            onTap: widget.onConflictTap,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.warning_amber,
                    size: 14,
                    color: Brand.warning,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.overlapsAnotherMeeting,
                    style: muted?.copyWith(color: Brand.warning),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final content = _content;
    if (content == null) {
      if (_loadFailed) {
        return Text(
          l10n.previewBodyFailed,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        );
      }
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (_hasHtml && _showWebView) {
      return EmailHtmlBody(
        content: content,
        allowRemoteImages: _loadImages,
        onOpenLink: widget.onOpenLink,
      );
    }
    return EmailTextBody(parsed: _parsed!, showEmptyNotice: !_isInvite);
  }

  List<Widget> _inviteResponse(BuildContext context) {
    if (!widget.email.isInvite) return const [];
    final l10n = AppLocalizations.of(context);
    final meeting = widget.matchingMeeting;
    Widget? child;
    if (meeting == null) {
      child = Align(
        alignment: Alignment.centerLeft,
        child: RespondedPill(label: l10n.removed, filled: true),
      );
    } else {
      switch (meeting.responseStatus) {
        case MeetingResponse.notResponded:
          child = RsvpRow(
            outlineColor: context.accentColor,
            onRsvp: widget.onRsvp,
          );
        case MeetingResponse.accepted ||
            MeetingResponse.tentativelyAccepted ||
            MeetingResponse.declined:
          child = Align(
            alignment: Alignment.centerLeft,
            child: RespondedPill(
              label: responseLabel(l10n, meeting.responseStatus) ?? '',
              filled: true,
            ),
          );
        case MeetingResponse.none || MeetingResponse.organizer:
          break;
      }
    }
    if (child == null) return const [];
    return [
      Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: child),
    ];
  }

  Widget _actionBar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: l10n.emailMarkUnread,
          icon: const Icon(Icons.mark_email_unread_outlined),
          onPressed: widget.onMarkUnread,
        ),
        const Spacer(),
        ReminderMenuButton(
          now: widget.now,
          reminder: widget.reminder,
          onRemind: (_, at) => widget.onRemind(at),
          onCancel: widget.onCancelReminder,
        ),
        EmailMenuButton(actions: filingActions, onSelected: _onFiling),
        IconButton(
          tooltip: l10n.emailForward,
          icon: const Icon(Icons.forward),
          onPressed: widget.onForward,
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: widget.onReply,
          icon: const Icon(Icons.reply, size: 18),
          label: Text(l10n.emailReply),
        ),
      ],
    );
  }
}
