// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:test/test.dart';

/// A [GraphApi] serving the fields below. A method named in [failures]
/// throws that error; every call is logged in [calls].
class FakeGraph implements GraphApi {
  Meeting? next;
  List<Meeting> later = [];
  List<Email> emails = [];
  int? totalCount;
  List<ChatMessage> chats = [];
  List<Meeting> calendar = [];
  Presence presence = Presence.available;
  String statusMessage = '';
  bool outOfOffice = false;
  WorkingHours? hours;
  Set<String> batchFailures = {};
  List<MailFolder> mailFolders = [];
  final Map<String, Object> failures = {};
  final List<String> calls = [];
  final List<(String, List<Object?>)> log = [];

  /// [log] as `method(arg, arg)` lines.
  List<String> get trace => [
    for (final (method, args) in log) '$method(${args.join(', ')})',
  ];
  final Map<String, Completer<void>> gates = {};
  final Map<String, String> moveResults = {};
  DateTime Function() clock = DateTime.now;

  Future<void> _call(String method, [List<Object?> args = const []]) async {
    calls.add(method);
    log.add((method, args));
    final gate = gates[method];
    if (gate != null) await gate.future;
    final failure = failures[method];
    if (failure != null) throw failure;
  }

  bool _userLoaded = false;

  @override
  Future<void> fetchUserId() async {
    await _call('fetchUserId');
    _userLoaded = true;
  }

  @override
  void clearUser() => _userLoaded = false;

  @override
  String get currentUserId => _userLoaded ? 'me-id' : '';

  @override
  String get currentUserMail => _userLoaded ? 'me@contoso.example' : '';

  @override
  String get currentTenantId => _userLoaded ? 'tenant' : '';

  @override
  String get userMailDomain => _userLoaded ? 'contoso.example' : '';

  @override
  Future<({Meeting? next, List<Meeting> laterToday})> todaysMeetings() async {
    await _call('todaysMeetings');
    return (next: next, laterToday: later);
  }

  @override
  Future<List<Meeting>> eventsInRange(DateTime start, DateTime end) async {
    await _call('eventsInRange', [start, end]);
    return calendar;
  }

  @override
  Future<String?> fetchInviteICalUId(String messageId) async {
    await _call('fetchInviteICalUId', [messageId]);
    return null;
  }

  @override
  Future<void> respondToMeeting(String id, MeetingResponse response) =>
      _call('respondToMeeting', [id, response]);

  @override
  Future<void> deleteEvent(String id) => _call('deleteEvent', [id]);

  @override
  Future<WorkingHours?> workingHours() async {
    await _call('workingHours');
    return hours;
  }

  @override
  Future<({List<Email> emails, int totalCount})> unreadEmails({
    int top = 20,
  }) async {
    await _call('unreadEmails', [top]);
    return (
      emails: emails.take(top).toList(),
      totalCount: totalCount ?? emails.length,
    );
  }

  @override
  Future<void> markEmailRead(String id) => _call('markEmailRead', [id]);

  @override
  Future<void> markEmailUnread(String id) => _call('markEmailUnread', [id]);

  @override
  Future<void> flagEmail(String id) => _call('flagEmail', [id]);

  @override
  Future<void> unflagEmail(String id) => _call('unflagEmail', [id]);

  @override
  Future<Set<String>> batchMarkRead(List<String> ids) async {
    await _call('batchMarkRead', [ids]);
    return batchFailures.intersection(ids.toSet());
  }

  @override
  Future<Set<String>> batchMarkUnread(List<String> ids) async {
    await _call('batchMarkUnread', [ids]);
    return {};
  }

  @override
  Future<Set<String>> batchSetFlagged(
    List<String> ids, {
    required bool flagged,
  }) async {
    await _call('batchSetFlagged', [ids, flagged]);
    return batchFailures.intersection(ids.toSet());
  }

  @override
  Future<String> moveMessage(String id, String toFolder) async {
    await _call('moveMessage', [id, toFolder]);
    return moveResults[id] ?? '$id-moved';
  }

  List<String> readChatsToday = [];

  @override
  Future<List<String>> idsOfReadChatsToday() async {
    await _call('idsOfReadChatsToday');
    return readChatsToday;
  }

  @override
  Future<List<ChatMessage>> unreadChats() async {
    await _call('unreadChats');
    return chats;
  }

  List<AddressBookEntry> sent = [];
  List<AddressBookEntry> partners = [];

  @override
  Future<List<AddressBookEntry>> sentRecipients({int top = 100}) async {
    await _call('sentRecipients');
    return sent;
  }

  @override
  Future<List<AddressBookEntry>> chatPartners() async {
    await _call('chatPartners');
    return partners;
  }

  @override
  Future<void> markChatRead(String chatId) => _call('markChatRead', [chatId]);

  @override
  Future<void> markChatUnread(String chatId) =>
      _call('markChatUnread', [chatId]);

  @override
  Future<({Presence presence, String statusMessage})> fetchPresence() async {
    await _call('fetchPresence');
    return (presence: presence, statusMessage: statusMessage);
  }

  @override
  Future<void> refreshPresenceSession({
    required PreferredPresenceStore store,
  }) => _call('refreshPresenceSession');

  @override
  Future<void> clearSessionPresence() => _call('clearSessionPresence');

  @override
  Future<PresenceApplyResult> applyPreferredPresence(
    Presence presence, {
    required PreferredPresenceStore store,
  }) async {
    await _call('applyPreferredPresence', [presence]);
    if (presence == Presence.unknown) {
      await store.clear();
      this.presence = Presence.available;
    } else {
      await store.pin(presence, now: clock());
      this.presence = presence;
    }
    return PresenceApplyResult(
      effective: this.presence,
      statusMessage: statusMessage,
      honored: true,
    );
  }

  @override
  Future<bool> fetchOutOfOfficeEnabled() async {
    await _call('fetchOutOfOfficeEnabled');
    return outOfOffice;
  }

  @override
  Future<void> enableAutomaticReplies(String defaultMessage) =>
      _call('enableAutomaticReplies');

  @override
  Future<void> disableAutomaticReplies() => _call('disableAutomaticReplies');

  @override
  Future<void> setStatusMessage(String content) =>
      _call('setStatusMessage', [content]);

  /// The Inbox, read and unread, newest first, for browse and search.
  List<Email> recent = [];

  @override
  Future<List<Email>> recentInbox({DateTime? before, int top = 50}) async {
    await _call('recentInbox', [before]);
    return recent
        .where((e) => before == null || e.received.isBefore(before))
        .take(top)
        .toList();
  }

  @override
  Future<List<Email>> searchEmails(String query, {int top = 25}) async {
    await _call('searchEmails', [query]);
    return recent.where((e) => e.subject.contains(query)).take(top).toList();
  }

  /// Chat pages by the link that asks for them; null asks for the first.
  Map<Uri?, ({List<ChatMessage> chats, Uri? nextLink})> chatPages = {};

  @override
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChatsPage(
    Uri? nextLink,
  ) async {
    await _call('recentChatsPage', [nextLink]);
    return chatPages[nextLink] ?? (chats: <ChatMessage>[], nextLink: null);
  }

  @override
  Future<List<MailFolder>> fetchMailFolders() async {
    await _call('fetchMailFolders');
    return mailFolders;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('FakeGraph: ${invocation.memberName}');
}

class FakeNotifier implements Notifier {
  List<LocalNotification>? meetingReminders;
  final List<List<LocalNotification>> shown = [];
  LocalNotification? brief;
  final Map<String, LocalNotification> scheduled = {};
  final List<String> cancelledIds = [];
  final List<String> cancelledPendingIds = [];
  int cancelAllCount = 0;
  int rearmCount = 0;

  @override
  Future<void> scheduleMeetingReminders(
    List<LocalNotification> reminders,
  ) async => meetingReminders = reminders;

  @override
  Future<void> clearMeetingReminders() async => meetingReminders = null;

  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async =>
      shown.add(nudges);

  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async =>
      this.brief = brief;

  @override
  Future<void> cancelDailyBrief() async => brief = null;

  @override
  Future<void> schedule(LocalNotification notification) async =>
      scheduled[notification.id] = notification;

  @override
  Future<void> cancel(String id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelPending(String id) async {
    cancelledPendingIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> rearm() async => rearmCount++;

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    meetingReminders = null;
    brief = null;
    scheduled.clear();
  }
}

/// A [Notifier] whose platform side is gone, as in a session without a
/// notification daemon: every call throws.
class FailingNotifier implements Notifier {
  int calls = 0;

  Never _fail() {
    calls++;
    throw StateError('No notification daemon');
  }

  @override
  Future<void> scheduleMeetingReminders(List<LocalNotification> r) async =>
      _fail();

  @override
  Future<void> clearMeetingReminders() async => _fail();

  @override
  Future<void> showNewMessages(List<LocalNotification> nudges) async => _fail();

  @override
  Future<void> scheduleDailyBrief(LocalNotification brief) async => _fail();

  @override
  Future<void> cancelDailyBrief() async => _fail();

  @override
  Future<void> schedule(LocalNotification notification) async => _fail();

  @override
  Future<void> cancel(String id) async => _fail();

  @override
  Future<void> cancelPending(String id) async => _fail();

  @override
  Future<void> rearm() async => _fail();

  @override
  Future<void> cancelAll() async => _fail();
}

/// Completes every delay at once except the [held] durations, which wait
/// for [release].
class FakeDelay {
  /// Holds the undo and banner lifetimes; everything else completes at once.
  FakeDelay() : held = {const Duration(seconds: 8), const Duration(seconds: 6)};

  final Set<Duration> held;
  final List<(Duration, Completer<void>)> pending = [];

  Future<void> call(Duration duration) {
    if (!held.contains(duration)) return Future.value();
    final completer = Completer<void>();
    pending.add((duration, completer));
    return completer.future;
  }

  Future<void> release(Duration duration) async {
    final due = pending.where((p) => p.$1 == duration).toList();
    for (final entry in due) {
      pending.remove(entry);
      entry.$2.complete();
    }
    await pumpEventQueue();
  }
}

Email email(
  String id, {
  String subject = 'Subject',
  String from = 'Sender',
  String fromAddress = 'sender@contoso.example',
  required DateTime received,
  bool isRead = false,
  bool isFlagged = false,
  String? meetingMessageType,
  DateTime? meetingStart,
  DateTime? meetingEnd,
  String? inferenceClassification,
}) => Email(
  id: id,
  subject: subject,
  from: from,
  fromAddress: fromAddress,
  preview: 'Preview of $id',
  received: received,
  isRead: isRead,
  isFlagged: isFlagged,
  meetingMessageType: meetingMessageType,
  meetingStart: meetingStart,
  meetingEnd: meetingEnd,
  inferenceClassification: inferenceClassification,
);

Meeting meeting(
  String id, {
  String? subject,
  required DateTime start,
  required DateTime end,
  MeetingResponse response = MeetingResponse.accepted,
  String? joinUrl,
}) => Meeting(
  id: id,
  subject: subject ?? 'Meeting $id',
  organizer: 'Organizer',
  organizerEmail: 'organizer@contoso.example',
  start: start,
  end: end,
  joinUrl: joinUrl,
  responseStatus: response,
  hasConflict: false,
);

ChatMessage chat(
  String chatId, {
  required DateTime sent,
  String from = 'Pat',
}) => ChatMessage(
  id: 'row-$chatId',
  chatId: chatId,
  topic: '',
  from: from,
  preview: 'Hello from $chatId',
  sent: sent,
  otherParticipants: const [],
  webUrl: null,
);
