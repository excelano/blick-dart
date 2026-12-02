// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../dialogs/move_to_folder_dialog.dart';
import '../summary/email_menu.dart';
import '../summary/email_row.dart';
import 'browse_list_support.dart';

const _searchDebounce = Duration(milliseconds: 300);
const emailPageSize = 50;

/// The full-screen mail list: the recent inbox with Show older, or search
/// results while the search field holds text.
///
/// Read, flag, archive, delete and move changes show at once and are undone
/// when [onEmailAction] or [onMoveEmail] throws. Opening a message marks it
/// read in the list once [onOpen] completes.
class EmailListView extends StatefulWidget {
  const EmailListView({
    super.key,
    required this.now,
    required this.search,
    required this.loadPage,
    required this.loadFolders,
    required this.isStarred,
    required this.hasStarredSenders,
    required this.reminders,
    required this.meetingFor,
    required this.onOpen,
    required this.onEmailAction,
    required this.onMoveEmail,
    required this.onRemind,
    required this.onRsvp,
    required this.onClose,
    this.pageSize = emailPageSize,
    this.solarClock,
    this.accountLabelOf,
  });

  final DateTime now;
  final SolarClock? solarClock;
  final int pageSize;
  final Future<List<Email>> Function(String query) search;

  /// The newest page when [before] is null, otherwise the page received
  /// before it.
  final Future<List<Email>> Function(DateTime? before) loadPage;
  final Future<List<MailFolder>> Function(Email email) loadFolders;
  final bool Function(Email email) isStarred;
  final bool hasStarredSenders;
  final Map<String, DateTime> reminders;
  final Meeting? Function(Email email) meetingFor;
  final Future<void> Function(Email email) onOpen;
  final Future<void> Function(Email email, EmailAction action) onEmailAction;
  final Future<void> Function(Email email, MailFolder folder) onMoveEmail;
  final void Function(Email email, ReminderPreset preset, DateTime when)
  onRemind;
  final void Function(Email email, MeetingResponse response) onRsvp;
  final VoidCallback onClose;

  /// The short name of the account an email belongs to, for its tag while
  /// viewing all accounts.
  final String? Function(Email email)? accountLabelOf;

  @override
  State<EmailListView> createState() => _EmailListViewState();
}

class _EmailListViewState extends State<EmailListView> {
  final _queryController = TextEditingController();
  Timer? _searchTimer;
  int _generation = 0;
  String _query = '';
  List<Email> _results = [];
  bool _searching = false;
  bool _searchFailed = false;

  List<Email> _inbox = [];
  bool _inboxLoaded = false;
  bool _inboxFailed = false;
  bool _hasOlder = false;
  bool _loadingOlder = false;
  bool _olderFailed = false;
  bool _starredOnly = false;

  @override
  void initState() {
    super.initState();
    _loadInbox();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  bool get _isSearchActive => _query.isNotEmpty;

  bool get _starredFilterActive => _starredOnly && widget.hasStarredSenders;

  List<Email> _filtered(List<Email> emails) => _starredFilterActive
      ? [
          for (final email in emails)
            if (widget.isStarred(email)) email,
        ]
      : emails;

  Future<void> _loadInbox() async {
    try {
      final page = await widget.loadPage(null);
      if (!mounted) return;
      setState(() {
        _inbox = page;
        _hasOlder = page.length >= widget.pageSize;
        _inboxLoaded = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _inboxFailed = true);
    }
  }

  Future<void> _loadOlder() async {
    if (_inbox.isEmpty || _loadingOlder) return;
    setState(() {
      _loadingOlder = true;
      _olderFailed = false;
    });
    try {
      final page = await widget.loadPage(_inbox.last.received);
      if (!mounted) return;
      final known = {for (final email in _inbox) email.id};
      setState(() {
        _inbox = [
          ..._inbox,
          for (final email in page)
            if (!known.contains(email.id)) email,
        ];
        _hasOlder = page.length >= widget.pageSize;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _olderFailed = true);
    }
    if (mounted) setState(() => _loadingOlder = false);
  }

  void _queryChanged(String raw) {
    final query = raw.trim();
    final mine = ++_generation;
    _searchTimer?.cancel();
    setState(() {
      _query = query;
      _searchFailed = false;
      _searching = query.isNotEmpty;
      if (query.isEmpty) _results = [];
    });
    if (query.isEmpty) return;
    _searchTimer = Timer(_searchDebounce, () => _runSearch(query, mine));
  }

  Future<void> _runSearch(String query, int mine) async {
    try {
      final found = await widget.search(query);
      if (!mounted || mine != _generation) return;
      setState(() {
        _results = found;
        _searching = false;
      });
    } on Object {
      if (!mounted || mine != _generation) return;
      setState(() {
        _searchFailed = true;
        _searching = false;
      });
    }
  }

  void _updateLocal(
    bool Function(Email) matches,
    Email Function(Email) change,
  ) {
    List<Email> apply(List<Email> emails) => [
      for (final email in emails) matches(email) ? change(email) : email,
    ];
    _inbox = apply(_inbox);
    _results = apply(_results);
  }

  void _dropLocal(String id) {
    _inbox = [
      for (final email in _inbox)
        if (email.id != id) email,
    ];
    _results = [
      for (final email in _results)
        if (email.id != id) email,
    ];
  }

  Future<void> _open(Email email) async {
    await widget.onOpen(email);
    if (!mounted) return;
    setState(
      () => _updateLocal(
        (e) => e.id == email.id,
        (e) => e.copyWith(isRead: true),
      ),
    );
  }

  Future<void> _act(Email email, EmailAction action) async {
    if (action == EmailAction.move) return _move(email);
    final inbox = _inbox;
    final results = _results;
    final hasLocalEffect = _applyLocally(email, action);
    if (hasLocalEffect) setState(() {});
    try {
      await widget.onEmailAction(email, action);
    } on Object {
      if (!mounted) return;
      setState(() {
        _inbox = inbox;
        _results = results;
      });
      return;
    }
    if (mounted) setState(() {});
  }

  bool _applyLocally(Email email, EmailAction action) {
    bool sameId(Email e) => e.id == email.id;
    Email read(Email e) => e.copyWith(isRead: true);
    switch (action) {
      case EmailAction.markRead:
        _updateLocal(sameId, read);
      case EmailAction.markUnread:
        _updateLocal(sameId, (e) => e.copyWith(isRead: false));
      case EmailAction.flag:
        _updateLocal(sameId, (e) => e.copyWith(isFlagged: true));
      case EmailAction.unflag:
        _updateLocal(sameId, (e) => e.copyWith(isFlagged: false));
      case EmailAction.archive || EmailAction.delete:
        _dropLocal(email.id);
      case EmailAction.markSenderRead:
        _updateLocal((e) => e.fromAddress == email.fromAddress, read);
      case EmailAction.markSubjectRead:
        final key = normalizedSubjectKey(email.subject);
        _updateLocal((e) => normalizedSubjectKey(e.subject) == key, read);
      case EmailAction.reply ||
          EmailAction.forward ||
          EmailAction.copySenderAddress ||
          EmailAction.starSender ||
          EmailAction.unstarSender ||
          EmailAction.move ||
          EmailAction.cancelReminder:
        return false;
    }
    return true;
  }

  Future<void> _move(Email email) async {
    final folder = await showMoveToFolderDialog(
      context,
      loadFolders: () => widget.loadFolders(email),
    );
    if (folder == null || !mounted) return;
    final inbox = _inbox;
    final results = _results;
    setState(() => _dropLocal(email.id));
    try {
      await widget.onMoveEmail(email, folder);
    } on Object {
      if (!mounted) return;
      setState(() {
        _inbox = inbox;
        _results = results;
      });
    }
  }

  int _unreadCount(List<Email> emails, bool Function(Email) matches) =>
      emails.where((email) => !email.isRead && matches(email)).length;

  Widget _list(List<Email> emails) {
    final showOlder = _hasOlder && !_isSearchActive;
    return ListView.builder(
      itemCount: emails.length + (showOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == emails.length) {
          return ShowOlderRow(
            isLoading: _loadingOlder,
            failed: _olderFailed,
            onPressed: _loadOlder,
          );
        }
        final email = emails[index];
        final subjectKey = normalizedSubjectKey(email.subject);
        return EmailRow(
          key: ValueKey(email.id),
          email: email,
          now: widget.now,
          solarClock: widget.solarClock,
          isStarred: widget.isStarred(email),
          reminder: widget.reminders[email.id],
          accountLabel: widget.accountLabelOf?.call(email),
          matchingMeeting: email.isInvite ? widget.meetingFor(email) : null,
          senderUnreadCount: _unreadCount(
            emails,
            (e) => e.fromAddress == email.fromAddress,
          ),
          subjectUnreadCount: _unreadCount(
            emails,
            (e) => normalizedSubjectKey(e.subject) == subjectKey,
          ),
          onTap: () => _open(email),
          onRsvp: (response) => widget.onRsvp(email, response),
          onConflictTap: () {},
          onAction: (action) => _act(email, action),
          onRemind: (preset, when) => widget.onRemind(email, preset, when),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final starred = _starredFilterActive;
    return BrowseScaffold(
      title: l10n.email,
      onClose: widget.onClose,
      actions: [
        if (widget.hasStarredSenders)
          StarredFilterButton(
            selected: _starredOnly,
            onPressed: () => setState(() => _starredOnly = !_starredOnly),
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _queryController,
            onChanged: _queryChanged,
            decoration: InputDecoration(
              hintText: l10n.searchAllMail,
              prefixIcon: const Icon(Icons.search),
              isDense: true,
            ),
          ),
        ),
      ),
      body: _isSearchActive
          ? BrowseListContent<Email>(
              items: _filtered(_results),
              isLoading: _searching,
              failed: _searchFailed,
              failedText: l10n.searchFailed,
              emptyText: starred
                  ? l10n.noStarredMessagesFound
                  : l10n.noMessagesFound,
              builder: _list,
            )
          : BrowseListContent<Email>(
              items: _filtered(_inbox),
              isLoading: !_inboxLoaded,
              failed: _inboxFailed,
              failedText: l10n.inboxLoadFailed,
              emptyText: starred ? l10n.noRecentStarredMail : l10n.inboxEmpty,
              builder: _list,
            ),
    );
  }
}
