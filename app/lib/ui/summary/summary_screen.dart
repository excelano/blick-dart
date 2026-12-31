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
import 'email_menu.dart';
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
const _topBarStackBelowWidth = 520.0;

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
  ({Selection selection, Workday workday, String? accountId})? _selected;
  Route<void>? _preview;
  bool _wide = false;

  AppController get _controller => widget.controller;

  /// The selected item, while the workday it was chosen from, or followed
  /// into, is the one shown.
  Selection? get _selection => switch (_selected) {
    (:final selection, :final workday, accountId: _)
        when identical(workday, _controller.workday) =>
      selection,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(_followWorkday);
    HardwareKeyboard.instance.addHandler(_onKey);
    _controller.notificationToOpen.addListener(_openNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openNotification());
  }

  @override
  void dispose() {
    _controller.removeListener(_followWorkday);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _controller.notificationToOpen.removeListener(_openNotification);
    super.dispose();
  }

  bool get _onTop => ModalRoute.of(context)?.isCurrent ?? true;

  /// Whether the summary, or the preview it opened, has the keyboard.
  bool get _showsMessage => _onTop || (_preview?.isCurrent ?? false);

  bool _onKey(KeyEvent event) {
    if (event is KeyUpEvent || !mounted) return false;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final control = keyboard.isControlPressed;
    final plain = !control && !keyboard.isAltPressed && !keyboard.isMetaPressed;
    if (plain && _showsMessage && _stepKey(key)) return true;
    if (event is KeyRepeatEvent) return false;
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
    if (plain && _showsMessage) return _messageKey(key);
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

  bool _stepKey(LogicalKeyboardKey key) {
    final step = switch (key) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.keyJ => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.keyK => -1,
      _ => 0,
    };
    if (step == 0) return false;
    _step(step);
    return true;
  }

  /// Acts on the open email or chat; archiving, deleting and keeping it
  /// unread move on to the next.
  bool _messageKey(LogicalKeyboardKey key) {
    switch (_selection) {
      case EmailSelection(:final email):
        final action = switch (key) {
          LogicalKeyboardKey.keyE ||
          LogicalKeyboardKey.backspace => EmailAction.archive,
          LogicalKeyboardKey.delete => EmailAction.delete,
          LogicalKeyboardKey.keyU => EmailAction.markUnread,
          LogicalKeyboardKey.keyR => EmailAction.reply,
          LogicalKeyboardKey.keyF => EmailAction.forward,
          _ => null,
        };
        if (action == null) return false;
        _actions.emailAction(context, email, action, onDisposed: _next);
        if (action == EmailAction.markUnread) _next();
        return true;
      case ChatSelection(:final chat):
        switch (key) {
          case LogicalKeyboardKey.keyU:
            unawaited(
              _controller.run((workday) => workday.markChatUnread(chat)),
            );
            _next();
          case LogicalKeyboardKey.keyR:
            _actions.replyToChat(context, chat);
          default:
            return false;
        }
        return true;
      case MeetingSelection() || null:
        return false;
    }
  }

  /// Opens the message [step] places on from the open one, or closes it past
  /// the last.
  void _step(int step) {
    final summary = _controller.workday?.summary;
    if (summary == null) return;
    final selection = _selection;
    final messages = shownMessages(
      summary,
      selection,
      combined: _controller.settings.combinedInbox,
    );
    final next = stepFrom(messages, selection, step);
    if (next == null) {
      _clearSelection();
    } else if (next.key != selection?.key) {
      _open(next);
    }
  }

  void _next() => _step(1);

  /// Keeps the selection when the workday shown changes, as the view
  /// switches or a merged workday is rebuilt, only while its item belongs to
  /// the new one, or the new one is the account it was chosen from.
  void _followWorkday() {
    final selected = _selected;
    final workday = _controller.workday;
    if (selected == null || identical(selected.workday, workday)) return;
    final (:selection, :accountId, workday: _) = selected;
    final stays =
        workday != null &&
        (selection.belongsTo(workday) ||
            (accountId != null &&
                accountId == _controller.accounts.viewed?.account.id));
    if (!stays) return _clearSelection();
    setState(
      () => _selected = (
        selection: selection,
        workday: workday,
        accountId: accountId,
      ),
    );
  }

  /// Opens [selection] in the pane, or in a narrow window over the summary,
  /// in place of the preview already open.
  void _open(Selection selection) {
    final workday = _controller.workday;
    if (workday == null) return;
    final accountId =
        selection.accountIdIn(workday) ??
        _controller.accounts.viewed?.account.id;
    setState(
      () => _selected = (
        selection: selection,
        workday: workday,
        accountId: accountId,
      ),
    );
    if (!_wide) _showPreview(selection);
  }

  void _showPreview(Selection selection) {
    final navigator = Navigator.of(context);
    final route = _actions.previewRoute(
      selection,
      onClose: _clearSelection,
      onDone: _next,
    );
    final shown = _preview;
    _preview = route;
    if (shown != null && shown.isActive) {
      navigator.replace(oldRoute: shown, newRoute: route);
    } else {
      unawaited(navigator.push(route));
    }
    unawaited(
      route.popped.then((_) {
        if (identical(_preview, route) && mounted) _clearSelection();
      }),
    );
  }

  void _clearSelection() {
    final preview = _preview;
    _preview = null;
    if (preview != null && preview.isActive) {
      if (preview.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(preview);
      }
    }
    setState(() => _selected = null);
  }

  void _openNotification() {
    final notification = _controller.notificationToOpen.value;
    final workday = _controller.workday;
    if (notification == null || workday == null || !mounted) return;
    _controller.notificationToOpen.value = null;
    final selection = _selectionFor(notification, workday);
    if (selection == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _open(selection);
  }

  Selection? _selectionFor(LocalNotification notification, Workday workday) {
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
      ).refreshed(workday);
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
      ).refreshed(workday);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _controller.clock]),
    builder: (context, _) {
      final workday = _controller.workday;
      if (workday == null) return const Scaffold();
      final selection = _selection?.refreshed(workday);
      final transient = workday.transientMessage;
      return Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  _TopBar(workday: workday, actions: _actions),
                  if (workday.lastRefreshFailed && workday.summary != null)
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
                          onDone: _next,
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
                                onClose: _clearSelection,
                                onDone: _next,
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
                    onDismissMessage: workday.dismissTransientMessage,
                    undoSummary: workday.pendingUndo?.summary,
                    onUndo: () => unawaited(
                      _controller.run((workday) => workday.performUndo()),
                    ),
                    onDismissUndo: workday.dismissUndo,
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
  const _TopBar({required this.workday, required this.actions});

  final Workday workday;
  final SummaryActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = workday.customStatusMessage;
    final filter = AccountFilter(accounts: actions.controller.accounts);
    final title = Text(
      appName,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: context.strongTextColor,
      ),
    );
    final presence = PresenceMenu(
      presence: workday.currentPresence,
      isOutOfOffice: workday.isOutOfOffice,
      mixed: actions.controller.mixedPresences,
      onSelect: actions.setPresence,
      onSelectOutOfOffice: actions.toggleOutOfOffice,
    );
    final statusButton = Align(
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
    );
    final buttons = [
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
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < _topBarStackBelowWidth
            ? Column(
                children: [
                  Row(
                    children: [
                      title,
                      const SizedBox(width: 12),
                      presence,
                      const Spacer(),
                      ...buttons,
                    ],
                  ),
                  Row(
                    children: [
                      filter,
                      Expanded(child: statusButton),
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  filter,
                  title,
                  const SizedBox(width: 12),
                  presence,
                  Expanded(child: statusButton),
                  ...buttons,
                ],
              ),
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
    required this.onDone,
    required this.wide,
  });

  final AppController controller;
  final SummaryActions actions;
  final Selection? selection;
  final ValueChanged<Selection> onOpen;

  /// Moves on from the open message, once an action has taken it away.
  final VoidCallback onDone;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final workday = controller.workday!;
    final summary = workday.summary;
    if (summary == null) return _NotLoaded(failed: workday.lastRefreshFailed);
    final l10n = AppLocalizations.of(context);
    final now = controller.clock.value;
    final active = workday.currentMeeting(now);
    final later = workday.remainingLaterToday(now);
    final combined = controller.settings.combinedInbox;
    final emails = withOpenEmail(summary.emails, selection);
    final chats = withOpenChat(summary.chats, selection);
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
                accountLabel: actions.tagFor(
                  workday.accountIdOfMeeting(active.id),
                ),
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
              accountLabel: actions.tagFor(
                workday.accountIdOfMeeting(meeting.id),
              ),
              onJoin: () => _meetingTapped(meeting),
              onConflictTap: () => actions.resolveConflict(context, meeting),
              onAction: (action) =>
                  actions.meetingAction(context, meeting, action),
            ),
          ),
        if (combined)
          ..._combinedSection(context, workday, summary, emails, chats)
        else ...[
          ..._chatSection(context, workday, summary, chats),
          ..._emailSection(context, workday, summary, emails),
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
    Workday workday,
    InboxSummary summary,
    List<ChatMessage> chats,
  ) {
    final l10n = AppLocalizations.of(context);
    return [
      _SectionHeader(
        title: l10n.chats,
        count: summary.chats.length,
        onOpen: () => actions.openChatList(context),
      ),
      if (chats.isEmpty)
        _EmptyAction(
          label: l10n.markTodaysChatsUnread,
          icon: Icons.chat_bubble_outline,
          busy: workday.activeBulkActivity == BulkActivity.todaysChats,
          onPressed: actions.markTodaysChatsUnread,
        ),
      for (final chat in chats) _chatRow(context, workday, chat),
    ];
  }

  List<Widget> _emailSection(
    BuildContext context,
    Workday workday,
    InboxSummary summary,
    List<Email> emails,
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
        trailing: _bulkMenu(workday, summary),
      ),
      if (emails.isEmpty) _markEmailsUnread(context, workday),
      for (final email in emails) _emailRow(context, workday, email, counts),
    ];
  }

  List<Widget> _combinedSection(
    BuildContext context,
    Workday workday,
    InboxSummary summary,
    List<Email> emails,
    List<ChatMessage> chats,
  ) {
    final l10n = AppLocalizations.of(context);
    final items = InboxItem.merged(emails: emails, chats: chats);
    final counts = _UnreadCounts(summary.emails);
    return [
      _SectionHeader(
        title: l10n.inbox,
        count: summary.emails.length + summary.chats.length,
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
        trailing: _bulkMenu(workday, summary),
      ),
      if (items.isEmpty) _markEmailsUnread(context, workday),
      for (final item in items)
        switch (item) {
          EmailItem(:final email) => _emailRow(context, workday, email, counts),
          ChatItem(:final chat) => _chatRow(context, workday, chat),
        },
    ];
  }

  Widget _markEmailsUnread(BuildContext context, Workday workday) =>
      _EmptyAction(
        label: AppLocalizations.of(context).bulkMarkUnreadToday,
        icon: Icons.mark_email_unread_outlined,
        busy: workday.activeBulkActivity == BulkActivity.todaysEmails,
        onPressed: actions.markTodaysEmailsUnread,
      );

  Widget _bulkMenu(Workday workday, InboxSummary summary) => BulkActionsMenu(
    emails: summary.emails,
    totalUnread: summary.totalUnreadEmails,
    isShowingAll: workday.showingAllEmails,
    isExternalSender: workday.isExternalSender,
    isBusy:
        workday.activeBulkActivity == BulkActivity.todaysEmails ||
        workday.activeBulkActivity == BulkActivity.flaggedEmails,
    onSelected: actions.bulkAction,
  );

  Widget _chatRow(BuildContext context, Workday workday, ChatMessage chat) {
    final selection = ChatSelection(chat);
    return _Selectable(
      selected: _isSelected(selection),
      child: ChatRow(
        chat: chat,
        now: controller.clock.value,
        solarClock: controller.solarClock,
        isStarred: workday.isStarredName(chat.from),
        accountLabel: actions.tagFor(workday.accountIdOfChat(chat)),
        onTap: () => onOpen(selection),
        onAction: (action) => actions.chatAction(context, chat, action),
      ),
    );
  }

  Widget _emailRow(
    BuildContext context,
    Workday workday,
    Email email,
    _UnreadCounts counts,
  ) {
    final selection = EmailSelection(email);
    final meeting = email.isInvite ? workday.meetingMatching(email) : null;
    return _Selectable(
      selected: _isSelected(selection),
      child: EmailRow(
        email: email,
        now: controller.clock.value,
        solarClock: controller.solarClock,
        isStarred: workday.isStarred(email),
        reminder: workday.reminders[email.id],
        accountLabel: actions.tagFor(workday.accountIdOfEmail(email.id)),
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
        onAction: (action) => actions.emailAction(
          context,
          email,
          action,
          onDisposed: _isSelected(selection) ? onDone : null,
        ),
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

/// A row that highlights while selected, and scrolls into view as it
/// becomes so.
class _Selectable extends StatefulWidget {
  const _Selectable({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  State<_Selectable> createState() => _SelectableState();
}

class _SelectableState extends State<_Selectable> {
  @override
  void initState() {
    super.initState();
    if (widget.selected) _showAfterLayout();
  }

  @override
  void didUpdateWidget(_Selectable old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _showAfterLayout();
  }

  void _showAfterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    for (final policy in [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      unawaited(Scrollable.ensureVisible(context, alignmentPolicy: policy));
    }
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: widget.selected
          ? context.accentColor.withValues(alpha: 0.14)
          : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: widget.child,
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
