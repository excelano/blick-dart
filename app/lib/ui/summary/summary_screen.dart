// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:math' as math;

import 'package:blick_core/blick_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_controller.dart';
import '../accounts/account_filter.dart';
import '../brand.dart';
import 'bulk_actions_menu.dart';
import 'chat_row.dart';
import 'detail_pane.dart';
import 'email_row.dart';
import 'inbox_banners.dart';
import 'later_meeting_row.dart';
import 'meeting_card.dart';
import 'menu_support.dart';
import 'presence_menu.dart';
import 'selection.dart';
import 'summary_actions.dart';
import 'summary_theme.dart';

/// Windows at least this wide show the list and a detail pane side by side.
const splitViewMinWidth = 900.0;
const _listMaxWidth = 460.0;

/// The day at a glance: the next meeting, the rest of today, unread chats
/// and email, with the selected item beside them in a wide window.
class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  late final _actions = SummaryActions(widget.controller);
  ({Selection selection, Inbox? inbox})? _selected;
  bool _wide = false;

  AppController get _controller => widget.controller;

  /// The selected item, while the inbox it was chosen from is the one shown.
  Selection? get _selection => switch (_selected) {
    (:final selection, :final inbox) when identical(inbox, _controller.inbox) =>
      selection,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _controller.notificationToOpen.addListener(_openNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openNotification());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _controller.notificationToOpen.removeListener(_openNotification);
    super.dispose();
  }

  bool get _onTop => ModalRoute.of(context)?.isCurrent ?? true;

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final key = event.logicalKey;
    final control = HardwareKeyboard.instance.isControlPressed;
    if (key == LogicalKeyboardKey.f5 ||
        (control && key == LogicalKeyboardKey.keyR)) {
      unawaited(_controller.refresh());
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_onTop) {
        if (_selection == null) return false;
        _clearSelection();
      } else {
        unawaited(Navigator.of(context).maybePop());
      }
      return true;
    }
    if (!control || !_onTop) return false;
    if (key == LogicalKeyboardKey.keyN) {
      _actions.compose(context);
      return true;
    }
    if (key == LogicalKeyboardKey.comma) {
      _actions.openSettings(context);
      return true;
    }
    return false;
  }

  void _open(Selection selection) {
    if (_wide) {
      setState(
        () => _selected = (selection: selection, inbox: _controller.inbox),
      );
    } else {
      unawaited(_actions.pushPreview(context, selection));
    }
  }

  void _clearSelection() => setState(() => _selected = null);

  void _openNotification() {
    final notification = _controller.notificationToOpen.value;
    final inbox = _controller.inbox;
    if (notification == null || inbox == null || !mounted) return;
    _controller.notificationToOpen.value = null;
    final selection = _selectionFor(notification, inbox);
    if (selection == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _open(selection);
  }

  Selection? _selectionFor(LocalNotification notification, Inbox inbox) {
    final payload = notification.payload;
    if (payload['emailId'] case final emailId?) {
      return EmailSelection(
        Email(
          id: emailId,
          subject: payload['emailSubject'] ?? '',
          from: payload['emailFrom'] ?? notification.title,
          fromAddress: payload['emailFromAddress'] ?? '',
          preview: payload['emailPreview'] ?? notification.body,
          received:
              DateTime.tryParse(payload['emailReceived'] ?? '') ??
              _controller.clock.value,
        ),
      ).refreshed(inbox);
    }
    if (payload['chatId'] case final chatId?) {
      return ChatSelection(
        ChatMessage(
          chatId: chatId,
          topic: notification.subtitle ?? '',
          from: notification.title,
          preview: notification.body,
          sent: _controller.clock.value,
          otherParticipants: const [],
          webUrl: null,
        ),
      ).refreshed(inbox);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _controller.clock]),
    builder: (context, _) {
      final inbox = _controller.inbox;
      if (inbox == null) return const Scaffold();
      final selection = _selection?.refreshed(inbox);
      final transient = inbox.transientMessage;
      return Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _TopBar(inbox: inbox, actions: _actions),
                  if (inbox.lastRefreshFailed && inbox.summary != null)
                    const _RefreshFailedBanner(),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        _wide = constraints.maxWidth >= splitViewMinWidth;
                        final list = _SummaryList(
                          controller: _controller,
                          actions: _actions,
                          selection: _wide ? selection : null,
                          onOpen: _open,
                          wide: _wide,
                        );
                        if (!_wide) return list;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: math.min(
                                _listMaxWidth,
                                constraints.maxWidth * 0.45,
                              ),
                              child: list,
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(
                              child: DetailPane(
                                selection: selection,
                                actions: _actions,
                                onDone: _clearSelection,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Center(
                  child: InboxBanners(
                    message: transient?.text,
                    isError: transient?.kind == TransientKind.error,
                    onDismissMessage: inbox.dismissTransientMessage,
                    undoSummary: inbox.pendingUndo?.summary,
                    onUndo: () => unawaited(
                      _controller.run((inbox) => inbox.performUndo()),
                    ),
                    onDismissUndo: inbox.dismissUndo,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.inbox, required this.actions});

  final Inbox inbox;
  final SummaryActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = inbox.customStatusMessage;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: Row(
        children: [
          AccountFilter(accounts: actions.controller.accounts),
          Text(
            appName,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: context.strongTextColor,
            ),
          ),
          const SizedBox(width: 12),
          PresenceMenu(
            presence: inbox.currentPresence,
            isOutOfOffice: inbox.isOutOfOffice,
            onSelect: actions.setPresence,
            onSelectOutOfOffice: actions.toggleOutOfOffice,
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => actions.editStatusMessage(context),
                child: Text(
                  status.isEmpty ? l10n.setStatusMessage : status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontStyle: FontStyle.italic,
                    color: context.mutedColor,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.newMessage,
            icon: const Icon(Icons.edit_square),
            color: context.accentColor,
            onPressed: () => actions.compose(context),
          ),
          IconButton(
            tooltip: l10n.refresh,
            icon: const Icon(Icons.refresh),
            color: context.accentColor,
            onPressed: () => unawaited(actions.controller.refresh()),
          ),
          IconButton(
            tooltip: l10n.agenda,
            icon: const Icon(Icons.calendar_month_outlined),
            color: context.accentColor,
            onPressed: () => actions.openAgenda(context),
          ),
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings_outlined),
            color: context.accentColor,
            onPressed: () => actions.openSettings(context),
          ),
        ],
      ),
    );
  }
}

class _RefreshFailedBanner extends StatelessWidget {
  const _RefreshFailedBanner();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Brand.warning.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        const Icon(Icons.warning_amber_rounded, size: 16, color: Brand.warning),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            AppLocalizations.of(context).refreshFailed,
            style: const TextStyle(
              color: Brand.warning,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

class _SummaryList extends StatelessWidget {
  const _SummaryList({
    required this.controller,
    required this.actions,
    required this.selection,
    required this.onOpen,
    required this.wide,
  });

  final AppController controller;
  final SummaryActions actions;
  final Selection? selection;
  final ValueChanged<Selection> onOpen;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final inbox = controller.inbox!;
    final summary = inbox.summary;
    if (summary == null) return _NotLoaded(failed: inbox.lastRefreshFailed);
    final l10n = AppLocalizations.of(context);
    final now = controller.clock.value;
    final active = inbox.currentMeeting(now);
    final later = inbox.remainingLaterToday(now);
    final combined = controller.settings.combinedInbox;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        if (active != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: _Selectable(
              selected: _isSelected(MeetingSelection(active)),
              child: MeetingCard(
                meeting: active,
                now: now,
                solarClock: controller.solarClock,
                onJoin: () => _meetingTapped(active),
                onRsvp: (response) => actions.respond(active, response),
                onConflictTap: () => actions.resolveConflict(context, active),
                onAction: (action) =>
                    actions.meetingAction(context, active, action),
              ),
            ),
          ),
        _SectionHeader(
          title: l10n.laterToday,
          count: later.length,
          onOpen: () => actions.openAgenda(context),
          trailing: IconButton(
            tooltip: l10n.newMeeting,
            icon: const Icon(Icons.edit_calendar_outlined, size: 20),
            color: context.accentColor,
            onPressed: () => actions.openNewMeeting(context),
          ),
        ),
        if (later.isEmpty)
          _EmptyAction(
            label: l10n.nothingElseToday,
            icon: Icons.calendar_today_outlined,
            onPressed: () => actions.openAgenda(context),
          ),
        for (final meeting in later)
          _Selectable(
            selected: _isSelected(MeetingSelection(meeting)),
            child: LaterMeetingRow(
              meeting: meeting,
              now: now,
              solarClock: controller.solarClock,
              onJoin: () => _meetingTapped(meeting),
              onConflictTap: () => actions.resolveConflict(context, meeting),
              onAction: (action) =>
                  actions.meetingAction(context, meeting, action),
            ),
          ),
        if (combined)
          ..._combinedSection(context, inbox, summary)
        else ...[
          ..._chatSection(context, inbox, summary),
          ..._emailSection(context, inbox, summary),
        ],
      ],
    );
  }

  bool _isSelected(Selection candidate) => selection?.key == candidate.key;

  void _meetingTapped(Meeting meeting) {
    if (wide) {
      onOpen(MeetingSelection(meeting));
    } else {
      actions.join(meeting);
    }
  }

  List<Widget> _chatSection(
    BuildContext context,
    Inbox inbox,
    InboxSummary summary,
  ) {
    final l10n = AppLocalizations.of(context);
    return [
      _SectionHeader(
        title: l10n.chats,
        count: summary.chats.length,
        onOpen: () => actions.openChatList(context),
      ),
      if (summary.chats.isEmpty)
        _EmptyAction(
          label: l10n.markTodaysChatsUnread,
          icon: Icons.chat_bubble_outline,
          busy: inbox.activeBulkActivity == BulkActivity.todaysChats,
          onPressed: actions.markTodaysChatsUnread,
        ),
      for (final chat in summary.chats) _chatRow(context, inbox, chat),
    ];
  }

  List<Widget> _emailSection(
    BuildContext context,
    Inbox inbox,
    InboxSummary summary,
  ) {
    final l10n = AppLocalizations.of(context);
    final extras = summary.totalUnreadEmails - summary.emails.length;
    final counts = _UnreadCounts(summary.emails);
    return [
      _SectionHeader(
        title: l10n.email,
        count: summary.emails.length,
        onOpen: () => actions.openEmailList(context),
        subtitle: extras > 0 ? l10n.moreUnread(extras) : null,
        trailing: _bulkMenu(inbox, summary),
      ),
      if (summary.emails.isEmpty) _markEmailsUnread(context, inbox),
      for (final email in summary.emails)
        _emailRow(context, inbox, email, counts),
    ];
  }

  List<Widget> _combinedSection(
    BuildContext context,
    Inbox inbox,
    InboxSummary summary,
  ) {
    final l10n = AppLocalizations.of(context);
    final items = InboxItem.merged(
      emails: summary.emails,
      chats: summary.chats,
    );
    final counts = _UnreadCounts(summary.emails);
    return [
      _SectionHeader(
        title: l10n.inbox,
        count: items.length,
        menu: [
          MenuAction(
            value: () => actions.openEmailList(context),
            label: l10n.allEmail,
            icon: Icons.mail_outline,
          ),
          MenuAction(
            value: () => actions.openChatList(context),
            label: l10n.allChats,
            icon: Icons.chat_bubble_outline,
          ),
        ],
        trailing: _bulkMenu(inbox, summary),
      ),
      if (items.isEmpty) _markEmailsUnread(context, inbox),
      for (final item in items)
        switch (item) {
          EmailItem(:final email) => _emailRow(context, inbox, email, counts),
          ChatItem(:final chat) => _chatRow(context, inbox, chat),
        },
    ];
  }

  Widget _markEmailsUnread(BuildContext context, Inbox inbox) => _EmptyAction(
    label: AppLocalizations.of(context).bulkMarkUnreadToday,
    icon: Icons.mark_email_unread_outlined,
    busy: inbox.activeBulkActivity == BulkActivity.todaysEmails,
    onPressed: actions.markTodaysEmailsUnread,
  );

  Widget _bulkMenu(Inbox inbox, InboxSummary summary) => BulkActionsMenu(
    emails: summary.emails,
    totalUnread: summary.totalUnreadEmails,
    isShowingAll: inbox.showingAllEmails,
    isExternalSender: inbox.isExternalSender,
    isBusy:
        inbox.activeBulkActivity == BulkActivity.todaysEmails ||
        inbox.activeBulkActivity == BulkActivity.flaggedEmails,
    onSelected: actions.bulkAction,
  );

  Widget _chatRow(BuildContext context, Inbox inbox, ChatMessage chat) {
    final selection = ChatSelection(chat);
    return _Selectable(
      selected: _isSelected(selection),
      child: ChatRow(
        chat: chat,
        now: controller.clock.value,
        solarClock: controller.solarClock,
        isStarred: inbox.isStarredName(chat.from),
        onTap: () => onOpen(selection),
        onAction: (action) => actions.chatAction(context, chat, action),
      ),
    );
  }

  Widget _emailRow(
    BuildContext context,
    Inbox inbox,
    Email email,
    _UnreadCounts counts,
  ) {
    final selection = EmailSelection(email);
    final meeting = email.isInvite ? inbox.meetingMatching(email) : null;
    return _Selectable(
      selected: _isSelected(selection),
      child: EmailRow(
        email: email,
        now: controller.clock.value,
        solarClock: controller.solarClock,
        isStarred: inbox.isStarred(email),
        reminder: inbox.reminders[email.id],
        matchingMeeting: meeting,
        senderUnreadCount: counts.fromSender(email),
        subjectUnreadCount: counts.withSubject(email),
        onTap: () => onOpen(selection),
        onRsvp: (response) {
          if (meeting != null) actions.respond(meeting, response);
        },
        onConflictTap: () {
          if (meeting != null) actions.resolveConflict(context, meeting);
        },
        onAction: (action) => actions.emailAction(context, email, action),
        onRemind: (_, at) => actions.remind(email, at),
      ),
    );
  }
}

class _UnreadCounts {
  _UnreadCounts(List<Email> emails) {
    for (final email in emails) {
      if (email.fromAddress.isNotEmpty) {
        _senders.update(email.fromAddress, (n) => n + 1, ifAbsent: () => 1);
      }
      final subject = normalizedSubjectKey(email.subject);
      if (subject.isNotEmpty) {
        _subjects.update(subject, (n) => n + 1, ifAbsent: () => 1);
      }
    }
  }

  final Map<String, int> _senders = {};
  final Map<String, int> _subjects = {};

  int fromSender(Email email) => _senders[email.fromAddress] ?? 0;

  int withSubject(Email email) =>
      _subjects[normalizedSubjectKey(email.subject)] ?? 0;
}

class _Selectable extends StatelessWidget {
  const _Selectable({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: selected ? context.accentColor.withValues(alpha: 0.14) : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    this.onOpen,
    this.menu,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final int count;
  final VoidCallback? onOpen;
  final List<MenuEntry<VoidCallback>>? menu;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.w600, color: context.mutedColor);
    final cluster = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title.toUpperCase(), style: style),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: style?.copyWith(color: context.accentColor),
            ),
          ),
          if (onOpen != null || this.menu != null) ...[
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: context.mutedColor),
          ],
        ],
      ),
    );
    final menu = this.menu;
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Row(
        children: [
          if (menu != null)
            MenuTrigger<VoidCallback>(
              entries: menu,
              tooltip: l10n.openFullList,
              onSelected: (open) => open(),
              child: cluster,
            )
          else if (onOpen case final onOpen?)
            Tooltip(
              message: l10n.openFullList,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onOpen,
                child: cluster,
              ),
            )
          else
            cluster,
          if (subtitle case final subtitle?)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.mutedColor),
                ),
              ),
            ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class _EmptyAction extends StatelessWidget {
  const _EmptyAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: busy ? null : onPressed,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          if (busy)
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.mutedColor,
              ),
            )
          else
            Icon(icon, size: 16, color: context.mutedColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.mutedColor),
            ),
          ),
        ],
      ),
    ),
  );
}

class _NotLoaded extends StatelessWidget {
  const _NotLoaded({required this.failed});

  final bool failed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (failed)
            const Icon(
              Icons.warning_amber_rounded,
              size: 40,
              color: Brand.warning,
            )
          else
            const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            failed ? l10n.couldNotLoadDay : l10n.loadingYourDay,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}
