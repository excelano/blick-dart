// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:collection';
import 'dart:typed_data';

import '../inbox/inbox.dart';
import '../inbox/inbox_state.dart';
import '../inbox/undo.dart';
import '../inbox/workday.dart';
import '../logic/conflicts.dart';
import '../logic/presence.dart';
import '../logic/recipient_suggest.dart';
import '../logic/starred_sender_store.dart';
import '../logic/working_hours.dart';
import '../model/chat.dart';
import '../model/email.dart';
import '../model/email_content.dart';
import '../model/mail_folder.dart';
import '../model/meeting.dart';
import '../model/outgoing_attachment.dart';

typedef _Account = ({String accountId, Inbox inbox});

/// Every open account's workday as one. Reads merge across the inboxes; an
/// action on an item runs on the inbox that owns it, and fails with a
/// [StateError] when no inbox does.
class MergedWorkday implements Workday {
  /// [accounts] is in account order, holds at least one account and is fixed
  /// for this workday's life. [delay] waits out the lifetime of the banner
  /// shown through [showTransientMessage].
  MergedWorkday(
    List<({String accountId, Inbox inbox})> accounts, {
    Future<void> Function(Duration)? delay,
  }) : _accounts = List.unmodifiable(accounts) {
    _transient = ExpiringValue(
      Inbox.transientLifetime,
      delay ?? Future<void>.delayed,
      _changed,
    );
    _latestTransient = _MostRecent(
      _accounts.length + 1,
      (source) => source < _accounts.length
          ? _accounts[source].inbox.transientMessage
          : _transient.value,
    );
    _latestUndo = _MostRecent(
      _accounts.length,
      (source) => _accounts[source].inbox.pendingUndo,
    );
    for (final account in _accounts) {
      account.inbox.addListener(_changed);
    }
  }

  final List<_Account> _accounts;
  final List<void Function()> _listeners = [];
  late final ExpiringValue<TransientMessage> _transient;
  late final _MostRecent<TransientMessage> _latestTransient;
  late final _MostRecent<UndoableBulkAction> _latestUndo;
  _Snapshot? _cached;

  _Snapshot get _snapshot => _cached ??= _Snapshot(_accounts);

  Inbox get _first => _accounts.first.inbox;

  /// Stops listening to the inboxes.
  void dispose() {
    for (final account in _accounts) {
      account.inbox.removeListener(_changed);
    }
    _listeners.clear();
  }

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    _cached = null;
    _latestTransient.observe();
    _latestUndo.observe();
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  // Ownership

  String? _accountId(int? index) =>
      index == null ? null : _accounts[index].accountId;

  Inbox _owner(int? index, String id) {
    if (index == null) throw StateError('no account holds $id');
    return _accounts[index].inbox;
  }

  Inbox _emailOwner(String emailId) =>
      _owner(_snapshot.emailOwners[emailId], emailId);

  Inbox _chatOwner(String chatKey) =>
      _owner(_snapshot.chatOwners[chatKey], chatKey);

  Inbox _meetingOwner(String meetingId) =>
      _owner(_snapshot.meetingOwners[meetingId], meetingId);

  @override
  String? accountIdOfEmail(String emailId) =>
      _accountId(_snapshot.emailOwners[emailId]);

  @override
  String? accountIdOfChat(ChatMessage chat) =>
      _accountId(_snapshot.chatOwners[_chatKey(chat)]);

  @override
  String? accountIdOfMeeting(String meetingId) =>
      _accountId(_snapshot.meetingOwners[meetingId]);

  // Reads

  @override
  InboxSummary? get summary => _snapshot.summary;

  @override
  bool get showingAllEmails => _first.showingAllEmails;

  @override
  bool get lastRefreshFailed =>
      _accounts.any((account) => account.inbox.lastRefreshFailed);

  @override
  UndoableBulkAction? get pendingUndo => _latestUndo.current?.value;

  @override
  TransientMessage? get transientMessage => _latestTransient.current?.value;

  @override
  BulkActivity? get activeBulkActivity => _accounts
      .map((account) => account.inbox.activeBulkActivity)
      .nonNulls
      .firstOrNull;

  @override
  List<StarredSender> get starredSenders {
    final seen = <String>{};
    return [
      for (final account in _accounts)
        for (final sender in account.inbox.starredSenders)
          if (seen.add(sender.address)) sender,
    ];
  }

  @override
  Map<String, DateTime> get reminders => {
    for (final account in _accounts) ...account.inbox.reminders,
  };

  @override
  WorkingHours? get workingHours => _first.workingHours;

  @override
  bool get isOutOfOffice => _first.isOutOfOffice;

  @override
  String get customStatusMessage => _first.customStatusMessage;

  @override
  Presence get currentPresence => _first.currentPresence;

  @override
  String get currentUserMail => _first.currentUserMail;

  @override
  String? get currentUserDomain => _first.currentUserDomain;

  @override
  List<Meeting> get agendaMeetings => _snapshot.agendaMeetings;

  @override
  List<Meeting> get allKnownMeetings => _snapshot.allKnownMeetings;

  @override
  Meeting? currentMeeting(DateTime referenceDate) =>
      _todayFrom(referenceDate).firstOrNull;

  @override
  List<Meeting> remainingLaterToday(DateTime referenceDate) =>
      _todayFrom(referenceDate).skip(1).toList();

  /// Every account's meetings of today that have not ended at
  /// [referenceDate], in start order.
  List<Meeting> _todayFrom(DateTime referenceDate) => _byStart([
    for (final (index, account) in _accounts.indexed)
      for (final meeting in [
        ?account.inbox.currentMeeting(referenceDate),
        ...account.inbox.remainingLaterToday(referenceDate),
      ])
        _snapshot.flagged(index, meeting),
  ]);

  @override
  Meeting? meetingWithId(String id) {
    final index = _snapshot.meetingOwners[id];
    if (index == null) return null;
    final meeting = _accounts[index].inbox.meetingWithId(id);
    return meeting == null ? null : _snapshot.flagged(index, meeting);
  }

  @override
  Meeting? meetingMatching(Email email) {
    final index = _snapshot.emailOwners[email.id];
    if (index == null) return null;
    final meeting = _accounts[index].inbox.meetingMatching(email);
    return meeting == null ? null : _snapshot.flagged(index, meeting);
  }

  @override
  bool isStarred(Email email) => _ownerOf(email)?.isStarred(email) ?? false;

  @override
  bool isStarredName(String displayName) =>
      _accounts.any((account) => account.inbox.isStarredName(displayName));

  @override
  List<AddressBookEntry> recipientSuggestions() {
    final seen = <String>{};
    return [
      for (final account in _accounts)
        for (final entry in account.inbox.recipientSuggestions())
          if (seen.add(entry.address.toLowerCase())) entry,
    ];
  }

  @override
  bool isExternalSender(Email email) =>
      _ownerOf(email)?.isExternalSender(email) ?? false;

  Inbox? _ownerOf(Email email) => switch (_snapshot.emailOwners[email.id]) {
    null => null,
    final index => _accounts[index].inbox,
  };

  // Actions on one email

  @override
  Future<void> markRead(String emailId) async =>
      _emailOwner(emailId).markRead(emailId);

  @override
  Future<void> markUnread(Email email) async =>
      _emailOwner(email.id).markUnread(email);

  @override
  Future<void> setFlagged(String emailId, {required bool flagged}) async =>
      _emailOwner(emailId).setFlagged(emailId, flagged: flagged);

  @override
  Future<void> archiveEmail(Email email) async =>
      _emailOwner(email.id).archiveEmail(email);

  @override
  Future<void> deleteEmail(Email email) async =>
      _emailOwner(email.id).deleteEmail(email);

  @override
  Future<void> moveEmail(Email email, MailFolder folder) async =>
      _emailOwner(email.id).moveEmail(email, folder);

  @override
  Future<EmailContent> fetchEmailContent(String emailId) async =>
      _emailOwner(emailId).fetchEmailContent(emailId);

  @override
  Future<Uint8List> downloadAttachment(
    String emailId,
    String attachmentId,
  ) async => _emailOwner(emailId).downloadAttachment(emailId, attachmentId);

  @override
  Future<void> star(Email email) async => _emailOwner(email.id).star(email);

  @override
  Future<void> remind(Email email, DateTime date) async =>
      _emailOwner(email.id).remind(email, date);

  /// Runs on the inbox holding the reminder, since a reminded email may have
  /// left every list.
  @override
  Future<void> cancelReminder(String emailId) async {
    final holder = _accounts
        .where((account) => account.inbox.reminders.containsKey(emailId))
        .firstOrNull;
    if (holder == null) throw StateError('no account holds $emailId');
    await holder.inbox.cancelReminder(emailId);
  }

  @override
  Future<void> setEmailReadFromBrowse(
    String emailId, {
    required bool isRead,
    required bool wasUnread,
  }) async => _emailOwner(
    emailId,
  ).setEmailReadFromBrowse(emailId, isRead: isRead, wasUnread: wasUnread);

  @override
  Future<void> setEmailFlaggedFromBrowse(
    String emailId, {
    required bool flagged,
  }) async =>
      _emailOwner(emailId).setEmailFlaggedFromBrowse(emailId, flagged: flagged);

  @override
  Future<void> replyAllToEmail(
    String emailId,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async => _emailOwner(
    emailId,
  ).replyAllToEmail(emailId, comment, attachments: attachments);

  @override
  Future<void> forwardEmail(
    String emailId,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments = const [],
  }) async => _emailOwner(
    emailId,
  ).forwardEmail(emailId, comment, to, attachments: attachments);

  @override
  Future<List<MailFolder>> mailFoldersFor(Email email) async =>
      _emailOwner(email.id).mailFoldersFor(email);

  // Actions on one chat

  @override
  Future<void> markChatRead(ChatMessage chat) async =>
      _chatOwner(_chatKey(chat)).markChatRead(chat);

  @override
  Future<void> markChatUnread(ChatMessage chat) async =>
      _chatOwner(_chatKey(chat)).markChatUnread(chat);

  @override
  Future<void> setChatReadFromBrowse(
    ChatMessage chat, {
    required bool isRead,
  }) async =>
      _chatOwner(_chatKey(chat)).setChatReadFromBrowse(chat, isRead: isRead);

  @override
  Future<ChatThread> fetchChatThread(String chatId) async =>
      _chatOwner(chatId).fetchChatThread(chatId);

  @override
  Future<void> sendChatMessage(String chatId, String content) async =>
      _chatOwner(chatId).sendChatMessage(chatId, content);

  // Actions on one meeting

  @override
  Future<void> respondToMeeting(
    MeetingResponse response, {
    String? meetingId,
  }) async {
    if (meetingId == null) {
      throw StateError('a merged workday answers only a named meeting');
    }
    await _meetingOwner(
      meetingId,
    ).respondToMeeting(response, meetingId: meetingId);
  }

  @override
  Future<void> deleteMeeting(String meetingId) async =>
      _meetingOwner(meetingId).deleteMeeting(meetingId);

  // Starred senders

  @override
  Future<void> starSender({
    required String displayName,
    required String address,
  }) => throw UnimplementedError('Task 4');

  @override
  Future<void> unstar(String address) => throw UnimplementedError('Task 4');

  // Bulk actions

  @override
  Future<void> markAllVisibleRead() => throw UnimplementedError('Task 4');

  @override
  Future<void> markOtherInboxRead() => throw UnimplementedError('Task 4');

  @override
  Future<void> markMeetingNoticesRead() => throw UnimplementedError('Task 4');

  @override
  Future<void> markMailingListsRead() => throw UnimplementedError('Task 4');

  @override
  Future<void> markExternalSendersRead() => throw UnimplementedError('Task 4');

  @override
  Future<void> markAllFromSenderRead(String address) =>
      throw UnimplementedError('Task 4');

  @override
  Future<void> markAllWithSubjectRead(String subject) =>
      throw UnimplementedError('Task 4');

  @override
  Future<void> setFlaggedAllVisible({required bool flagged}) =>
      throw UnimplementedError('Task 4');

  @override
  Future<void> markTodayUnread() => throw UnimplementedError('Task 4');

  @override
  Future<void> markFlaggedUnread() => throw UnimplementedError('Task 4');

  @override
  Future<void> markTodayChatsUnread() => throw UnimplementedError('Task 4');

  // Lists

  @override
  Future<void> refreshAgenda({int days = Inbox.agendaDayCount}) =>
      throw UnimplementedError('Task 4');

  @override
  Future<List<Email>> recentInbox({DateTime? before}) =>
      throw UnimplementedError('Task 4');

  @override
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChats({
    Uri? after,
  }) => throw UnimplementedError('Task 4');

  @override
  Future<List<Email>> searchEmails(String query) =>
      throw UnimplementedError('Task 4');

  @override
  Future<void> loadWorkingHours() => throw UnimplementedError('Task 4');

  // Banners

  @override
  Future<void> performUndo() async {
    final latest = _latestUndo.current;
    if (latest == null) return;
    await _accounts[latest.source].inbox.performUndo();
  }

  @override
  void dismissUndo() {
    final latest = _latestUndo.current;
    if (latest == null) return;
    _accounts[latest.source].inbox.dismissUndo();
  }

  @override
  void showTransientMessage(String text, TransientKind kind) =>
      _transient.set(TransientMessage(text, kind));

  /// Clears every banner, so an older one does not surface in its place.
  @override
  void dismissTransientMessage() {
    _transient.clear();
    for (final account in _accounts) {
      account.inbox.dismissTransientMessage();
    }
  }
}

/// A chat thread's key: its Graph chat id, or its row id for a legacy chat
/// that has none.
String _chatKey(ChatMessage chat) => chat.chatId ?? chat.id;

/// [meetings] in start order, keeping account order among equal starts.
List<Meeting> _byStart(List<Meeting> meetings) =>
    _stableSorted(meetings, (a, b) => a.start.compareTo(b.start));

List<T> _stableSorted<T>(List<T> items, int Function(T a, T b) compare) {
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final order = compare(a.$2, b.$2);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    });
  return [for (final (_, item) in indexed) item];
}

/// What the inboxes hold, merged, as of the last change. Each part is built
/// on first read.
class _Snapshot {
  _Snapshot(this._accounts);

  final List<_Account> _accounts;

  late final InboxSummary? summary = _mergeSummaries();

  /// Item id to the index of the first account holding it.
  late final Map<String, int> emailOwners = _firstHolders(
    (inbox) => [for (final email in inbox.summary?.emails ?? []) email.id],
  );

  late final Map<String, int> chatOwners = _firstHolders(
    (inbox) => [for (final chat in inbox.summary?.chats ?? []) _chatKey(chat)],
  );

  late final Map<String, int> meetingOwners = _firstHolders(
    (inbox) => [for (final meeting in inbox.allKnownMeetings) meeting.id],
  );

  late final List<Meeting> agendaMeetings = _byStart([
    for (final (index, account) in _accounts.indexed)
      for (final meeting in account.inbox.agendaMeetings)
        flagged(index, meeting),
  ]);

  late final List<Meeting> allKnownMeetings = _byStart([
    for (final (index, account) in _accounts.indexed)
      for (final meeting in account.inbox.allKnownMeetings)
        flagged(index, meeting),
  ]);

  /// Per account, the ids of its meetings that overlap a meeting in any
  /// account.
  late final List<Set<String>> _conflicting = _markConflictsAcrossAccounts();

  /// [meeting] of the account at [index], flagged against every account.
  Meeting flagged(int index, Meeting meeting) =>
      meeting.copyWith(hasConflict: _conflicting[index].contains(meeting.id));

  InboxSummary? _mergeSummaries() {
    final summaries = [for (final account in _accounts) ?account.inbox.summary];
    if (summaries.isEmpty) return null;
    return InboxSummary(
      emails: UnmodifiableListView(
        _stableSorted([
          for (final summary in summaries) ...summary.emails,
        ], (a, b) => b.received.compareTo(a.received)),
      ),
      chats: UnmodifiableListView(
        _stableSorted([
          for (final summary in summaries) ...summary.chats,
        ], (a, b) => b.sent.compareTo(a.sent)),
      ),
      totalUnreadEmails: summaries.fold(
        0,
        (total, summary) => total + summary.totalUnreadEmails,
      ),
    );
  }

  Map<String, int> _firstHolders(List<String> Function(Inbox inbox) idsOf) {
    final owners = <String, int>{};
    for (final (index, account) in _accounts.indexed) {
      for (final id in idsOf(account.inbox)) {
        owners.putIfAbsent(id, () => index);
      }
    }
    return owners;
  }

  List<Set<String>> _markConflictsAcrossAccounts() {
    final pool = [
      for (final (index, account) in _accounts.indexed)
        for (final meeting in account.inbox.allKnownMeetings) (index, meeting),
    ];
    final marked = markConflicts([for (final (_, meeting) in pool) meeting]);
    final conflicting = [for (final _ in _accounts) <String>{}];
    for (final (position, meeting) in marked.indexed) {
      if (meeting.hasConflict) conflicting[pool[position].$1].add(meeting.id);
    }
    return conflicting;
  }
}

/// Of several sources of a value that comes and goes, the one set most
/// recently that still holds a value.
class _MostRecent<T extends Object> {
  _MostRecent(int count, this._read)
    : _seen = List.filled(count, null),
      _recency = [for (var source = 0; source < count; source++) source];

  final T? Function(int source) _read;
  final List<T?> _seen;

  /// Sources, most recently set first.
  final List<int> _recency;

  /// Notes every source whose value changed to a new one since the last call.
  void observe() {
    for (var source = 0; source < _seen.length; source++) {
      final value = _read(source);
      if (identical(value, _seen[source])) continue;
      _seen[source] = value;
      if (value == null) continue;
      _recency
        ..remove(source)
        ..insert(0, source);
    }
  }

  ({int source, T value})? get current {
    for (final source in _recency) {
      final value = _read(source);
      if (value != null) return (source: source, value: value);
    }
    return null;
  }
}
