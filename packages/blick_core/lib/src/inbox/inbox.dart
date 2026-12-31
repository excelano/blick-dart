// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../auth/auth_session.dart';
import '../graph/graph_api.dart';
import '../graph/graph_error.dart';
import '../klartext/options.dart';
import '../logic/app_time_formatting.dart';
import '../logic/automatic_presence.dart';
import '../logic/email_address_validation.dart';
import '../logic/free_busy.dart';
import '../logic/key_value_store.dart';
import '../logic/new_message_tracker.dart';
import '../logic/preferred_presence_store.dart';
import '../logic/presence.dart';
import '../logic/recipient_suggest.dart';
import '../logic/starred_sender_store.dart';
import '../logic/subject_normalizer.dart';
import '../logic/wall_clock.dart';
import '../logic/working_hours.dart';
import '../model/chat.dart';
import '../model/email.dart';
import '../model/email_content.dart';
import '../model/mail_folder.dart';
import '../model/meeting.dart';
import '../model/outgoing_attachment.dart';
import 'inbox_state.dart';
import 'meetings_store.dart';
import 'notifier.dart';
import 'nudge_scope.dart';
import 'undo.dart';
import 'workday.dart';

part 'bulk.dart';
part 'chat_actions.dart';
part 'mail_actions.dart';
part 'meeting_actions.dart';
part 'notifications.dart';
part 'presence_actions.dart';

/// The signed-in user's workday: today's meetings, the unread glance, Teams
/// chats and presence, with every action on them. Actions are optimistic
/// where the iOS app's are, and revert on a Graph failure.
///
/// [SignInRequired] is never swallowed: an action that hits it reverts and
/// rethrows it, so the app can route to sign-in.
class Inbox extends _InboxCore
    with
        _MeetingActions,
        _PresenceActions,
        _MailActions,
        _BulkActions,
        _ChatActions,
        _NotificationActions
    implements Workday {
  /// [delay] waits out the undo and banner lifetimes and the spinner floor;
  /// [isWindowFocused] suppresses the new-message nudge while the user is
  /// looking at the window; [isUserPresent] gates the presence session a
  /// refresh renews, so Blick does not keep an absent user Available.
  Inbox({
    required super.graph,
    required super.notifier,
    required super.store,
    super.now,
    super.delay,
    super.isWindowFocused,
    super.isUserPresent,
  });

  /// Graph caps `$top` at 1000.
  static const fullEmailCap = 999;

  /// Days the agenda spans, counting today.
  static const agendaDayCount = 7;

  /// Minutes per free/busy slot.
  static const freeBusyInterval = 30;

  /// Messages per page of the browse list.
  static const recentPageSize = 50;
  static const undoLifetime = Duration(seconds: 8);
  static const transientLifetime = Duration(seconds: 6);

  /// How long the people read for suggestions are used before a composer
  /// reads them again.
  static const contactsLifetime = Duration(minutes: 5);
  static const spinnerFloor = Duration(milliseconds: 400);
  static const defaultOutOfOfficeMessage =
      "I'm currently out of the office and will respond when I return.";

  /// Reloads everything. Sets [lastRefreshFailed] when any Graph read failed,
  /// and clears it when none did. A call while one runs joins it.
  @override
  Future<void> refresh() {
    final running = _refreshing;
    if (running != null) return running;
    final next = _refreshing = _refreshOnce();
    return next.whenComplete(() {
      if (identical(_refreshing, next)) _refreshing = null;
    });
  }

  Future<void> _refreshOnce() async {
    var anyFailed = false;
    if (!_didFetchUserId) {
      try {
        await _graph.fetchUserId();
        _didFetchUserId = true;
      } catch (error, stack) {
        _rethrowSignIn(error, stack);
        anyFailed = true;
      }
    }
    final userIdReady = _didFetchUserId;

    if (_isUserPresent()) {
      await _graph.refreshPresenceSession(store: _preferredStore);
    }

    final (meetings, emails, chats, presence, outOfOffice) = await _parallel((
      _fetchMeetings(),
      _fetchEmails(),
      _fetchChats(userIdReady: userIdReady),
      _fetchPresence(),
      _fetchOutOfOffice(),
    ));
    _summary = _Summary(
      [...emails.emails],
      [...chats.chats],
      emails.totalCount,
    );
    _meetings.loadToday(next: meetings.next, laterToday: meetings.laterToday);
    _changed();
    await _rebuildInviteCaches(emails.emails);
    _currentPresence = presence.presence;
    _customStatusMessage = presence.statusMessage;
    _isOutOfOffice = outOfOffice;
    _changed();
    await reconcileAutomaticPresence();
    _lastRefreshedAt = _now();
    _lastRefreshFailed =
        anyFailed || meetings.failed || emails.failed || chats.failed;
    _changed();
    await _nudgeNewMessages(
      emails: emails.failed ? null : emails.emails,
      chats: chats.failed ? null : chats.chats,
    );
    await _rescheduleMeetingReminders();
    await reloadReminders();
  }

  /// Skips the refresh when the last one finished within [threshold], so a
  /// quick return to the window does not refetch.
  Future<void> refreshIfStale({
    Duration threshold = const Duration(seconds: 30),
  }) async {
    final last = _lastRefreshedAt;
    if (last != null && _now().difference(last) < threshold) return;
    await refresh();
  }

  /// Ends Blick's presence session at once, before sign-out, instead of
  /// leaving the user Available until it lapses. Best effort.
  Future<void> endPresenceSession() async {
    try {
      await _graph.clearSessionPresence();
    } on Object {
      return;
    }
  }

  /// Takes the settings the app holds and acts on what changed: meeting
  /// reminders are scheduled or cleared.
  Future<void> applyPreferences(InboxPreferences next) async {
    final previous = _preferences;
    if (next == previous) return;
    _preferences = next;
    _changed();
    if (next.meetingReminders != previous.meetingReminders) {
      await _rescheduleMeetingReminders();
    }
  }

  /// Drops everything tied to the signed-in account, for sign-out: the next
  /// user may be a different account. Starred senders are a device
  /// preference and stay. The inbox is finished afterwards: a refresh still
  /// in flight changes no notification.
  Future<void> reset() async {
    _finished = true;
    _summary = null;
    _didFetchUserId = false;
    _lastRefreshedAt = null;
    _contacts = const [];
    _contactsLoadedAt = null;
    _lastRefreshFailed = false;
    _undo.clear();
    _transient.clear();
    _activeBulkActivity = null;
    _currentPresence = Presence.unknown;
    _customStatusMessage = '';
    _isOutOfOffice = false;
    _workingHours = null;
    _meetings.clear();
    _reminders = {};
    _graph.clearUser();
    _changed();
    await _tracker.reset();
    await _store.remove(_InboxCore._remindersKey);
    await _preferredStore.clear();
    await _automaticStore.setAutomaticExpiry(null);
    try {
      await _notifier.cancelAll();
    } on Object {
      return;
    }
  }
}

abstract class _InboxCore {
  _InboxCore({
    required GraphApi graph,
    required Notifier notifier,
    required KeyValueStore store,
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
    bool Function()? isWindowFocused,
    bool Function()? isUserPresent,
  }) : _graph = graph,
       _notifier = notifier,
       _store = store,
       _now = now ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed,
       _isWindowFocused = isWindowFocused ?? (() => false),
       _isUserPresent = isUserPresent ?? (() => true),
       _preferredStore = PreferredPresenceStore(store),
       _automaticStore = AutomaticPresenceStore(store),
       _starredStore = StarredSenderStore(store),
       _tracker = NewMessageTracker(store),
       _showingAllEmails = store.getString(_showingAllEmailsKey) == 'true' {
    _undo = ExpiringValue(Inbox.undoLifetime, _delay, _changed);
    _transient = ExpiringValue(Inbox.transientLifetime, _delay, _changed);
    _reloadStarredSenders();
    _reminders = _loadReminders();
  }

  static const _showingAllEmailsKey = 'showingAllEmails';
  static const _remindersKey = 'emailReminders';

  final GraphApi _graph;
  final Notifier _notifier;
  final KeyValueStore _store;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;
  final bool Function() _isWindowFocused;
  final bool Function() _isUserPresent;
  final PreferredPresenceStore _preferredStore;
  final AutomaticPresenceStore _automaticStore;
  final StarredSenderStore _starredStore;
  final NewMessageTracker _tracker;
  final MeetingsStore _meetings = MeetingsStore();
  final List<void Function()> _listeners = [];
  late final ExpiringValue<UndoableBulkAction> _undo;
  late final ExpiringValue<TransientMessage> _transient;

  _Summary? _summary;
  Future<void>? _refreshing;
  bool _finished = false;
  bool _didFetchUserId = false;
  DateTime? _lastRefreshedAt;
  List<AddressBookEntry> _contacts = const [];
  DateTime? _contactsLoadedAt;
  Set<String> _starredAddresses = {};
  Map<String, LocalNotification> _reminders = {};

  /// The unread glance; null before the first refresh and after [Inbox.reset].
  InboxSummary? get summary => switch (_summary) {
    null => null,
    final s => InboxSummary(
      emails: UnmodifiableListView(s.emails),
      chats: UnmodifiableListView(s.chats),
      totalUnreadEmails: s.totalUnreadEmails,
    ),
  };

  /// True to lift the newest-20 cap on unread mail (to [Inbox.fullEmailCap]).
  /// Persisted.
  bool get showingAllEmails => _showingAllEmails;
  bool _showingAllEmails;

  /// True when the last refresh hit a Graph error; the next clean refresh
  /// clears it.
  bool get lastRefreshFailed => _lastRefreshFailed;
  bool _lastRefreshFailed = false;

  /// The most recent reversible action, for [Inbox.undoLifetime].
  UndoableBulkAction? get pendingUndo => _undo.value;

  /// A short banner note, for [Inbox.transientLifetime].
  TransientMessage? get transientMessage => _transient.value;

  /// The fetch-first "mark unread" action in flight, or null; one at a time.
  BulkActivity? get activeBulkActivity => _activeBulkActivity;
  BulkActivity? _activeBulkActivity;

  List<StarredSender> get starredSenders => _starredSenders;
  List<StarredSender> _starredSenders = const [];

  /// Email id to when its reminder fires.
  Map<String, DateTime> get reminders => {
    for (final MapEntry(key: id, value: reminder) in _reminders.entries)
      id: reminder.fireAt!,
  };

  /// The user's Outlook working hours; loaded while
  /// [InboxPreferences.offlineOutsideWorkingHours] is on.
  WorkingHours? get workingHours => _workingHours;
  WorkingHours? _workingHours;

  bool get isOutOfOffice => _isOutOfOffice;
  bool _isOutOfOffice = false;

  /// The Teams status message; empty when none is set.
  String get customStatusMessage => _customStatusMessage;
  String _customStatusMessage = '';

  /// Unknown before the first refresh and after [Inbox.reset].
  Presence get currentPresence => _currentPresence;
  Presence _currentPresence = Presence.unknown;

  InboxPreferences get preferences => _preferences;
  InboxPreferences _preferences = const InboxPreferences();

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  /// Runs a [Notifier] call and reports whether it worked. A platform
  /// failure, such as a session without a notification daemon, never escapes
  /// an action or stops a refresh. After [Inbox.reset] it does nothing.
  Future<bool> _notify(Future<void> Function() call) async {
    if (_finished) return false;
    try {
      await call();
      return true;
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return false;
    }
  }

  Future<void> refresh();

  Future<void> markRead(String emailId);

  bool isExternalSender(Email email);

  // Counts and identity

  /// The server's unread total, not the length of the capped list.
  int get unreadEmailCount => _summary?.totalUnreadEmails ?? 0;

  int get unreadChatCount => _summary?.chats.length ?? 0;

  int get remainingMeetingCount => _meetings.todayCount;

  /// An inbox is one account's own, so it owns no ids of other accounts.
  String? accountIdOfEmail(String emailId) => null;

  String? accountIdOfChat(ChatMessage chat) => null;

  String? accountIdOfMeeting(String meetingId) => null;

  String get currentUserMail => _graph.currentUserMail;

  /// The signed-in user's mail domain, or null before `/me` has loaded.
  String? get currentUserDomain =>
      EmailAddressValidation.domainOf(_graph.currentUserMail);

  /// Toggles the unread cap and refetches only the mail.
  Future<void> setShowingAllEmails(bool show) async {
    if (show == _showingAllEmails) return;
    _showingAllEmails = show;
    _changed();
    await _store.setString(_showingAllEmailsKey, '$show');
    await _reloadEmails();
  }

  // Fetches shared by refresh and the actions

  int get _emailTop => _showingAllEmails ? Inbox.fullEmailCap : 20;

  Future<({List<Email> emails, int totalCount, bool failed})> _fetchEmails({
    int? top,
  }) async {
    try {
      final result = await _graph.unreadEmails(top: top ?? _emailTop);
      return (
        emails: result.emails,
        totalCount: result.totalCount,
        failed: false,
      );
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return (emails: <Email>[], totalCount: 0, failed: true);
    }
  }

  /// Puts a fresh mail fetch on the glance and rebuilds the invite caches,
  /// so invite rows never point at events that left the unread window.
  Future<void> _applyEmailsResult(
    ({List<Email> emails, int totalCount, bool failed}) result,
  ) async {
    final summary = _summary;
    if (summary != null) {
      summary.emails = [...result.emails];
      summary.totalUnreadEmails = result.totalCount;
      _changed();
    }
    await _rebuildInviteCaches(result.emails);
  }

  Future<void> _reloadEmails() async {
    final result = await _fetchEmails();
    await _applyEmailsResult(result);
    if (result.failed) {
      _lastRefreshFailed = true;
      _changed();
    }
  }

  Future<void> _rebuildInviteCaches(List<Email> emails);

  // Undo and transient messages

  void _setPendingUndo(UndoableBulkAction action) => _undo.set(action);

  /// Offers [undo] for an action on [count] items, summarized by [describe].
  void _setCountedUndo(
    int count,
    String Function(int count) describe,
    Future<void> Function() undo,
  ) => _setPendingUndo(
    UndoableBulkAction(
      summary: describe(count),
      undo: undo,
      count: count,
      describe: describe,
    ),
  );

  void dismissUndo() => _undo.clear();

  Future<void> performUndo() async {
    final action = _undo.take();
    if (action == null) return;
    await action.undo();
  }

  void showTransientMessage(String text, TransientKind kind) =>
      _transient.set(TransientMessage(text, kind));

  void dismissTransientMessage() => _transient.clear();

  /// Runs a fetch-first "mark unread" action behind [activeBulkActivity],
  /// for at least [Inbox.spinnerFloor] so a fast answer does not strobe the
  /// spinner. [work] returns how many items it flipped: none shows
  /// [nothing], or hands it to [onNothing] when given; a failure shows
  /// [failure]. A second tap while one runs is dropped.
  Future<void> _runBulkUnread(
    BulkActivity activity, {
    void Function(String note)? onNothing,
    required String nothing,
    required String failure,
    required Future<int> Function() work,
  }) async {
    if (_activeBulkActivity != null) return;
    _activeBulkActivity = activity;
    _changed();
    final start = _now();
    try {
      final count = await work();
      await _enforceSpinnerFloor(start);
      _activeBulkActivity = null;
      _changed();
      if (count == 0 && onNothing != null) {
        onNothing(nothing);
      } else if (count == 0) {
        showTransientMessage(nothing, TransientKind.info);
      }
    } catch (error, stack) {
      await _enforceSpinnerFloor(start);
      _activeBulkActivity = null;
      _changed();
      _rethrowSignIn(error, stack);
      showTransientMessage(failure, TransientKind.error);
    }
  }

  Future<void> _enforceSpinnerFloor(DateTime start) async {
    final elapsed = _now().difference(start);
    if (elapsed < Inbox.spinnerFloor) {
      await _delay(Inbox.spinnerFloor - elapsed);
    }
  }

  // Starred senders and reminders read at construction

  void _reloadStarredSenders() {
    _starredSenders = _starredStore.all();
    _starredAddresses = {for (final sender in _starredSenders) sender.address};
  }

  Map<String, LocalNotification> _loadReminders() {
    final text = _store.getString(_remindersKey);
    if (text == null) return {};
    try {
      return {
        for (final MapEntry(key: id, value: json)
            in (jsonDecode(text) as Map<String, Object?>).entries)
          id: _reminderFromJson(json as Map<String, Object?>),
      };
    } on FormatException {
      return {};
    } on TypeError {
      return {};
    }
  }
}

class _Summary {
  _Summary(this.emails, this.chats, this.totalUnreadEmails);

  List<Email> emails;
  List<ChatMessage> chats;
  int totalUnreadEmails;
}

/// Rethrows [error] when it is [SignInRequired], which no action swallows.
void _rethrowSignIn(Object error, StackTrace stack) {
  if (error is SignInRequired) Error.throwWithStackTrace(error, stack);
}

/// Awaits the five refresh reads together. Each read handles its own
/// failures and lets only [SignInRequired] through, so that is what a
/// failure here is.
Future<(A, B, C, D, E)> _parallel<A, B, C, D, E>(
  (Future<A>, Future<B>, Future<C>, Future<D>, Future<E>) futures,
) async {
  try {
    return await futures.wait;
  } on ParallelWaitError catch (error) {
    final (
      a,
      b,
      c,
      d,
      e,
    ) = error.errors
        as (AsyncError?, AsyncError?, AsyncError?, AsyncError?, AsyncError?);
    final first = (a ?? b ?? c ?? d ?? e)!;
    Error.throwWithStackTrace(first.error, first.stackTrace);
  }
}

/// Inserts [item] before the first element [isOlder] than it, keeping a
/// newest-first list in order.
void _insertByDate<T>(List<T> list, T item, bool Function(T other) isOlder) {
  final index = list.indexWhere(isOlder);
  list.insert(index < 0 ? list.length : index, item);
}

LocalNotification _reminderFromJson(Map<String, Object?> json) =>
    LocalNotification(
      id: json['id'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String?,
      body: json['body'] as String,
      group: json['group'] as String,
      fireAt: DateTime.parse(json['fireAt'] as String),
      payload: Map<String, String>.from(json['payload'] as Map),
    );

Map<String, Object?> _reminderToJson(LocalNotification reminder) => {
  'id': reminder.id,
  'title': reminder.title,
  'subtitle': reminder.subtitle,
  'body': reminder.body,
  'group': reminder.group,
  'fireAt': reminder.fireAt!.toUtc().toIso8601String(),
  'payload': reminder.payload,
};
