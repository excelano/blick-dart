// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:collection';
import 'dart:typed_data';

import '../auth/auth_session.dart';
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

/// What a merged workday hands the one that replaces it: the account id of
/// every email (by id), chat (by chat id, else row id) and meeting (by id)
/// it has shown, and each account's next chat page link (by account id) for
/// every link it handed out.
typedef MergedMemory = ({
  Map<String, String> emails,
  Map<String, String> chats,
  Map<String, String> meetings,
  Map<Uri, Map<String, Uri>> chatPages,
});

/// Every open account's workday as one. Reads merge across the inboxes; an
/// action on an item runs on the inbox that owns it, and fails with a
/// [StateError] when no inbox does.
class MergedWorkday implements Workday {
  /// [accounts] is in account order, holds at least one account and is fixed
  /// for this workday's life. [delay] waits out the lifetime of the banner
  /// shown through [showTransientMessage]. [onSignInRequired] hears of each
  /// account whose call threw [SignInRequired]; while it is set, an action
  /// run in every account goes on past that account and does not rethrow.
  /// [memory], from the workday this one replaces, keeps the owners of items
  /// already shown and the chat page links handed out; entries for accounts
  /// not in [accounts] drop.
  MergedWorkday(
    List<({String accountId, Inbox inbox})> accounts, {
    Future<void> Function(Duration)? delay,
    void Function(String accountId)? onSignInRequired,
    MergedMemory? memory,
  }) : _accounts = List.unmodifiable(accounts),
       _onSignInRequired = onSignInRequired {
    if (memory != null) {
      for (final (into, from) in [
        (_rememberedEmails, memory.emails),
        (_rememberedChats, memory.chats),
        (_rememberedMeetings, memory.meetings),
      ]) {
        into.addAll({
          for (final MapEntry(:key, :value) in from.entries)
            if (_indexOf(value) != null) key: value,
        });
      }
      _chatPageLinks.addAll({
        for (final MapEntry(key: link, value: links)
            in memory.chatPages.entries)
          link: {
            for (final MapEntry(:key, :value) in links.entries)
              if (_indexOf(key) != null) key: value,
          },
      });
    }
    _remember();
    _transient = ExpiringValue(
      Inbox.transientLifetime,
      delay ?? Future<void>.delayed,
      _changed,
    );
    _combinedUndo = ExpiringValue(
      Inbox.undoLifetime,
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
      _accounts.length + 1,
      (source) => source < _accounts.length
          ? _accounts[source].inbox.pendingUndo
          : _combinedUndo.value,
    );
    for (final account in _accounts) {
      account.inbox.addListener(_changed);
    }
  }

  final List<_Account> _accounts;
  final void Function(String accountId)? _onSignInRequired;
  final List<void Function()> _listeners = [];
  bool _disposed = false;
  late final ExpiringValue<TransientMessage> _transient;
  late final ExpiringValue<UndoableBulkAction> _combinedUndo;
  late final _MostRecent<TransientMessage> _latestTransient;
  late final _MostRecent<UndoableBulkAction> _latestUndo;
  _Snapshot? _cached;

  /// The account of every item this workday has shown, in a summary, the
  /// meetings or a list, for as long as it lives; consulted after the
  /// snapshot's, so an item read off the summary keeps its owner.
  final Map<String, String> _rememberedEmails = {};
  final Map<String, String> _rememberedChats = {};
  final Map<String, String> _rememberedMeetings = {};

  /// What this workday remembers so far, to seed the one that replaces it.
  MergedMemory get memory => (
    emails: Map.unmodifiable(_rememberedEmails),
    chats: Map.unmodifiable(_rememberedChats),
    meetings: Map.unmodifiable(_rememberedMeetings),
    chatPages: Map.unmodifiable(_chatPageLinks),
  );

  /// Notes [accountId], when it is one of this workday's, as the owner of the
  /// email [emailId] and the chat [chatId], unless they already have one.
  void rememberOwner(String accountId, {String? emailId, String? chatId}) {
    if (_indexOf(accountId) == null) return;
    if (emailId != null) {
      _rememberedEmails.putIfAbsent(emailId, () => accountId);
    }
    if (chatId != null) {
      _rememberedChats.putIfAbsent(chatId, () => accountId);
    }
  }

  /// Each account's next chat page link, by account id, for the link handed
  /// out for them; an account with no more has none.
  final Map<Uri, Map<String, Uri>> _chatPageLinks = {};

  _Snapshot get _snapshot => _cached ??= _Snapshot(_accounts);

  Inbox get _first => _accounts.first.inbox;

  /// Stops listening to the inboxes and lets its own banners go.
  void dispose() {
    _disposed = true;
    for (final account in _accounts) {
      account.inbox.removeListener(_changed);
    }
    _listeners.clear();
    _transient.clear();
    _combinedUndo.clear();
  }

  @override
  void addListener(void Function() listener) => _listeners.add(listener);

  @override
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    _cached = null;
    _remember();
    _latestTransient.observe();
    _latestUndo.observe();
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  // Ownership

  /// Notes the owner of every item the inboxes hold now; the first account
  /// to hold an item keeps it.
  void _remember() {
    for (final (:accountId, :inbox) in _accounts) {
      final summary = inbox.summary;
      for (final email in summary?.emails ?? const <Email>[]) {
        _rememberedEmails.putIfAbsent(email.id, () => accountId);
      }
      for (final chat in summary?.chats ?? const <ChatMessage>[]) {
        _rememberedChats.putIfAbsent(_chatKey(chat), () => accountId);
      }
      for (final meeting in inbox.allKnownMeetings) {
        _rememberedMeetings.putIfAbsent(meeting.id, () => accountId);
      }
    }
  }

  int? _indexOf(String? accountId) {
    if (accountId == null) return null;
    final index = _accounts.indexWhere((a) => a.accountId == accountId);
    return index < 0 ? null : index;
  }

  int? _emailIndex(String emailId) =>
      _snapshot.emailOwners[emailId] ??
      _indexOf(_rememberedEmails[emailId]) ??
      _reminderIndex(emailId);

  /// The account holding a reminder of [emailId], which may have left every
  /// list.
  int? _reminderIndex(String emailId) {
    final index = _accounts.indexWhere(
      (account) => account.inbox.reminders.containsKey(emailId),
    );
    return index < 0 ? null : index;
  }

  int? _chatIndex(String chatKey) =>
      _snapshot.chatOwners[chatKey] ?? _indexOf(_rememberedChats[chatKey]);

  int? _meetingIndex(String meetingId) =>
      _snapshot.meetingOwners[meetingId] ??
      _indexOf(_rememberedMeetings[meetingId]);

  String? _accountId(int? index) =>
      index == null ? null : _accounts[index].accountId;

  Inbox? _inboxAt(int? index) => index == null ? null : _accounts[index].inbox;

  int _owner(int? index, String id) =>
      index ?? (throw StateError('no account holds $id'));

  Future<T> _inEmailOwner<T>(
    String emailId,
    Future<T> Function(Inbox inbox) call,
  ) async => _in(_owner(_emailIndex(emailId), emailId), call);

  Future<T> _inChatOwner<T>(
    String chatKey,
    Future<T> Function(Inbox inbox) call,
  ) async => _in(_owner(_chatIndex(chatKey), chatKey), call);

  Future<T> _inMeetingOwner<T>(
    String meetingId,
    Future<T> Function(Inbox inbox) call,
  ) async => _in(_owner(_meetingIndex(meetingId), meetingId), call);

  /// Runs [call] on the inbox of the account at [index], reporting a
  /// [SignInRequired] for that account before rethrowing it.
  Future<T> _in<T>(int index, Future<T> Function(Inbox inbox) call) async {
    try {
      return await call(_accounts[index].inbox);
    } on SignInRequired {
      _onSignInRequired?.call(_accounts[index].accountId);
      rethrow;
    }
  }

  @override
  String? accountIdOfEmail(String emailId) => _accountId(_emailIndex(emailId));

  @override
  String? accountIdOfChat(ChatMessage chat) =>
      _accountId(_chatIndex(_chatKey(chat)));

  @override
  String? accountIdOfMeeting(String meetingId) =>
      _accountId(_meetingIndex(meetingId));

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

  /// Sorted as each account sorts its own.
  @override
  List<StarredSender> get starredSenders {
    final seen = <String>{};
    return [
      for (final account in _accounts)
        for (final sender in account.inbox.starredSenders)
          if (seen.add(sender.address)) sender,
    ]..sort(StarredSender.byName);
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
    final index = _emailIndex(email.id);
    if (index == null) return null;
    final meeting = _accounts[index].inbox.meetingMatching(email);
    return meeting == null ? null : _snapshot.flagged(index, meeting);
  }

  @override
  bool isStarred(Email email) =>
      _inboxAt(_emailIndex(email.id))?.isStarred(email) ?? false;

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
      _inboxAt(_emailIndex(email.id))?.isExternalSender(email) ?? false;

  // Actions on one email

  @override
  Future<void> markRead(String emailId) async =>
      _inEmailOwner(emailId, (inbox) => inbox.markRead(emailId));

  @override
  Future<void> markUnread(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.markUnread(email));

  @override
  Future<void> setFlagged(String emailId, {required bool flagged}) async =>
      _inEmailOwner(
        emailId,
        (inbox) => inbox.setFlagged(emailId, flagged: flagged),
      );

  @override
  Future<void> archiveEmail(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.archiveEmail(email));

  @override
  Future<void> deleteEmail(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.deleteEmail(email));

  @override
  Future<void> moveEmail(Email email, MailFolder folder) async =>
      _inEmailOwner(email.id, (inbox) => inbox.moveEmail(email, folder));

  @override
  Future<EmailContent> fetchEmailContent(String emailId) async =>
      _inEmailOwner(emailId, (inbox) => inbox.fetchEmailContent(emailId));

  @override
  Future<Uint8List> downloadAttachment(
    String emailId,
    String attachmentId,
  ) async => _inEmailOwner(
    emailId,
    (inbox) => inbox.downloadAttachment(emailId, attachmentId),
  );

  @override
  Future<void> star(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.star(email));

  @override
  Future<void> unstarSenderOf(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.unstarSenderOf(email));

  @override
  Future<void> remind(Email email, DateTime date) async =>
      _inEmailOwner(email.id, (inbox) => inbox.remind(email, date));

  /// Runs on the inbox holding the reminder.
  @override
  Future<void> cancelReminder(String emailId) async => _in(
    _owner(_reminderIndex(emailId), emailId),
    (inbox) => inbox.cancelReminder(emailId),
  );

  @override
  Future<void> setEmailReadFromBrowse(
    String emailId, {
    required bool isRead,
    required bool wasUnread,
  }) async => _inEmailOwner(
    emailId,
    (inbox) => inbox.setEmailReadFromBrowse(
      emailId,
      isRead: isRead,
      wasUnread: wasUnread,
    ),
  );

  @override
  Future<void> setEmailFlaggedFromBrowse(
    String emailId, {
    required bool flagged,
  }) async => _inEmailOwner(
    emailId,
    (inbox) => inbox.setEmailFlaggedFromBrowse(emailId, flagged: flagged),
  );

  @override
  Future<void> replyAllToEmail(
    String emailId,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async => _inEmailOwner(
    emailId,
    (inbox) =>
        inbox.replyAllToEmail(emailId, comment, attachments: attachments),
  );

  @override
  Future<void> forwardEmail(
    String emailId,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments = const [],
  }) async => _inEmailOwner(
    emailId,
    (inbox) =>
        inbox.forwardEmail(emailId, comment, to, attachments: attachments),
  );

  @override
  Future<List<MailFolder>> mailFoldersFor(Email email) async =>
      _inEmailOwner(email.id, (inbox) => inbox.mailFoldersFor(email));

  // Actions on one chat

  @override
  Future<void> markChatRead(ChatMessage chat) async =>
      _inChatOwner(_chatKey(chat), (inbox) => inbox.markChatRead(chat));

  @override
  Future<void> markChatUnread(ChatMessage chat) async =>
      _inChatOwner(_chatKey(chat), (inbox) => inbox.markChatUnread(chat));

  @override
  Future<void> setChatReadFromBrowse(
    ChatMessage chat, {
    required bool isRead,
  }) async => _inChatOwner(
    _chatKey(chat),
    (inbox) => inbox.setChatReadFromBrowse(chat, isRead: isRead),
  );

  @override
  Future<ChatThread> fetchChatThread(String chatId) async =>
      _inChatOwner(chatId, (inbox) => inbox.fetchChatThread(chatId));

  @override
  Future<void> sendChatMessage(String chatId, String content) async =>
      _inChatOwner(chatId, (inbox) => inbox.sendChatMessage(chatId, content));

  // Actions on one meeting

  @override
  Future<void> respondToMeeting(
    MeetingResponse response, {
    String? meetingId,
  }) async {
    if (meetingId == null) {
      throw StateError('a merged workday answers only a named meeting');
    }
    await _inMeetingOwner(
      meetingId,
      (inbox) => inbox.respondToMeeting(response, meetingId: meetingId),
    );
  }

  @override
  Future<void> deleteMeeting(String meetingId) async =>
      _inMeetingOwner(meetingId, (inbox) => inbox.deleteMeeting(meetingId));

  // Starred senders

  /// Stars the sender in every account.
  @override
  Future<void> starSender({
    required String displayName,
    required String address,
  }) => _everyInbox(
    (inbox) => inbox.starSender(displayName: displayName, address: address),
  );

  /// Unstars the sender in every account that starred it.
  @override
  Future<void> unstar(String address) {
    final normalized = StarredSender.normalize(address);
    return _settle({
      for (final (index, account) in _accounts.indexed)
        if (account.inbox.starredSenders.any((s) => s.address == normalized))
          index: (inbox) => inbox.unstar(address),
    });
  }

  // Bulk actions

  @override
  Future<void> markAllVisibleRead() =>
      _bulk((inbox) => inbox.markAllVisibleRead());

  @override
  Future<void> markOtherInboxRead() =>
      _bulk((inbox) => inbox.markOtherInboxRead());

  @override
  Future<void> markMeetingNoticesRead() =>
      _bulk((inbox) => inbox.markMeetingNoticesRead());

  @override
  Future<void> markMailingListsRead() =>
      _bulk((inbox) => inbox.markMailingListsRead());

  @override
  Future<void> markExternalSendersRead() =>
      _bulk((inbox) => inbox.markExternalSendersRead());

  @override
  Future<void> markAllFromSenderRead(String address) =>
      _bulk((inbox) => inbox.markAllFromSenderRead(address));

  @override
  Future<void> markAllWithSubjectRead(String subject) =>
      _bulk((inbox) => inbox.markAllWithSubjectRead(subject));

  @override
  Future<void> setFlaggedAllVisible({required bool flagged}) =>
      _bulk((inbox) => inbox.setFlaggedAllVisible(flagged: flagged));

  @override
  Future<void> markTodayUnread() => _bulkUnread(
    (inbox, onNothing) => inbox.markTodayUnread(onNothing: onNothing),
  );

  @override
  Future<void> markFlaggedUnread() => _bulkUnread(
    (inbox, onNothing) => inbox.markFlaggedUnread(onNothing: onNothing),
  );

  @override
  Future<void> markTodayChatsUnread() => _bulkUnread(
    (inbox, onNothing) => inbox.markTodayChatsUnread(onNothing: onNothing),
  );

  /// Runs [action] in every account, then offers the bulk undos it left in
  /// more than one account as one, with their counts summed. A failure in
  /// one account is rethrown once that undo is offered.
  Future<void> _bulk(Future<void> Function(Inbox inbox) action) async {
    final before = [for (final account in _accounts) account.inbox.pendingUndo];
    try {
      await _everyInbox(action);
    } finally {
      if (!_disposed) _combineUndos(before);
    }
  }

  /// [_bulk] for an action that may find nothing to do: the accounts keep
  /// their "nothing" notes to themselves, and one shows only when every
  /// account had nothing.
  Future<void> _bulkUnread(
    Future<void> Function(Inbox inbox, void Function(String note) onNothing)
    action,
  ) async {
    final notes = <String>[];
    await _bulk((inbox) => action(inbox, notes.add));
    if (notes.length == _accounts.length && !_disposed) {
      showTransientMessage(notes.first, TransientKind.info);
    }
  }

  void _combineUndos(List<UndoableBulkAction?> before) {
    final parts = [
      for (final (index, account) in _accounts.indexed)
        if (account.inbox.pendingUndo case final undo?
            when undo.describe != null && !identical(undo, before[index]))
          (index: index, undo: undo),
    ];
    if (parts.length < 2) return;
    final first = parts.first.undo;
    final count = parts.fold(0, (total, part) => total + part.undo.count);
    _combinedUndo.set(
      UndoableBulkAction(
        summary: first.describe!(count),
        count: count,
        describe: first.describe,
        undo: () => _settle({
          for (final part in parts) part.index: (_) => part.undo.undo(),
        }),
      ),
    );
    for (final part in parts) {
      _accounts[part.index].inbox.dismissUndo();
    }
  }

  /// [_settle] with [call] in every account.
  Future<List<T?>> _everyInbox<T>(Future<T> Function(Inbox inbox) call) =>
      _settle({for (final (index, _) in _accounts.indexed) index: call});

  /// Runs each of [calls] in the account at its index, all at once. When all
  /// have finished, rethrows the first failure in account order, leaving out
  /// a [SignInRequired] already reported through the sign-in callback;
  /// otherwise returns each account's result, null where none.
  Future<List<T?>> _settle<T>(
    Map<int, Future<T> Function(Inbox inbox)> calls,
  ) async {
    final results = List<T?>.filled(_accounts.length, null);
    final failures = List<({Object error, StackTrace stack})?>.filled(
      _accounts.length,
      null,
    );
    Future<void> run(int index, Future<T> Function(Inbox inbox) call) async {
      try {
        results[index] = await _in(index, call);
      } catch (error, stack) {
        failures[index] = (error: error, stack: stack);
      }
    }

    await Future.wait([
      for (final MapEntry(key: index, value: call) in calls.entries)
        run(index, call),
    ]);
    final failure = failures.nonNulls
        .where((f) => f.error is! SignInRequired || _onSignInRequired == null)
        .firstOrNull;
    if (failure != null) {
      Error.throwWithStackTrace(failure.error, failure.stack);
    }
    return results;
  }

  // Lists

  @override
  Future<void> refreshAgenda({int days = Inbox.agendaDayCount}) =>
      _everyInbox((inbox) => inbox.refreshAgenda(days: days));

  /// One page from every account received before [before], newest first.
  /// The page stops at the oldest email of the full account page that ends
  /// latest, so that the next page, asked before the oldest shown, misses
  /// none of any account's mail.
  @override
  Future<List<Email>> recentInbox({DateTime? before}) async {
    final pages = [
      for (final page in await _everyInbox(
        (inbox) => inbox.recentInbox(before: before),
      ))
        page ?? const <Email>[],
    ];
    final fullPageEnds = [
      for (final page in pages)
        if (page.length >= Inbox.recentPageSize) page.last.received,
    ];
    final cutoff = fullPageEnds.isEmpty
        ? null
        : fullPageEnds.reduce((a, b) => a.isAfter(b) ? a : b);
    return _mergedEmails([
      for (final page in pages)
        [
          for (final email in page)
            if (cutoff == null || !email.received.isBefore(cutoff)) email,
        ],
    ]);
  }

  @override
  Future<List<Email>> searchEmails(String query) async => _mergedEmails([
    for (final page in await _everyInbox((inbox) => inbox.searchEmails(query)))
      page ?? const <Email>[],
  ]);

  /// [pages], one per account, merged newest first, their owners noted.
  List<Email> _mergedEmails(List<List<Email>> pages) {
    for (final (index, page) in pages.indexed) {
      for (final email in page) {
        _rememberedEmails.putIfAbsent(
          email.id,
          () => _accounts[index].accountId,
        );
      }
    }
    return _stableSorted([
      for (final page in pages) ...page,
    ], (a, b) => b.received.compareTo(a.received));
  }

  /// The first page of every account's chats, or with [after] the next page
  /// of each account that has more. The link handed out stands for every
  /// account's own.
  @override
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChats({
    Uri? after,
  }) async {
    final links = after == null
        ? null
        : _chatPageLinks[after] ??
              (throw ArgumentError.value(after, 'after', 'was not handed out'));
    final pages = [
      for (final page in await _settle({
        for (final (index, account) in _accounts.indexed)
          if (links == null)
            index: (inbox) => inbox.recentChats()
          else if (links[account.accountId] case final link?)
            index: (inbox) => inbox.recentChats(after: link),
      }))
        page ?? (chats: const <ChatMessage>[], nextLink: null),
    ];
    for (final (index, page) in pages.indexed) {
      for (final chat in page.chats) {
        _rememberedChats.putIfAbsent(
          _chatKey(chat),
          () => _accounts[index].accountId,
        );
      }
    }
    final nextLinks = {
      for (final (index, page) in pages.indexed)
        _accounts[index].accountId: ?page.nextLink,
    };
    Uri? nextLink;
    if (nextLinks.isNotEmpty) {
      nextLink = Uri(
        scheme: 'blick-merged',
        path: 'chats/${_chatPageLinks.length}',
      );
      _chatPageLinks[nextLink] = nextLinks;
    }
    return (
      chats: _stableSorted([
        for (final page in pages) ...page.chats,
      ], (a, b) => b.sent.compareTo(a.sent)),
      nextLink: nextLink,
    );
  }

  @override
  Future<void> loadWorkingHours() =>
      _everyInbox((inbox) => inbox.loadWorkingHours());

  // Banners

  /// Runs the undo [pendingUndo] shows, clearing every other as
  /// [dismissUndo] does.
  @override
  Future<void> performUndo() async {
    final latest = _latestUndo.current;
    if (latest == null) return;
    dismissUndo();
    if (latest.source == _accounts.length) {
      await latest.value.undo();
    } else {
      await _in(latest.source, (_) => latest.value.undo());
    }
  }

  /// Clears every pending undo, so an older one does not surface in its
  /// place.
  @override
  void dismissUndo() {
    _combinedUndo.clear();
    for (final account in _accounts) {
      account.inbox.dismissUndo();
    }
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
