// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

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
import 'inbox_state.dart';
import 'undo.dart';

/// The workday the screens read and act on: one account's [Inbox], or
/// several accounts merged. Everything sender-bound, such as sending a
/// message or scheduling a meeting, stays on [Inbox].
abstract interface class Workday {
  void addListener(void Function() listener);

  void removeListener(void Function() listener);

  // Reads

  /// The unread glance; null before the first refresh.
  InboxSummary? get summary;

  bool get showingAllEmails;

  /// True when the last refresh hit a Graph error.
  bool get lastRefreshFailed;

  UndoableBulkAction? get pendingUndo;

  TransientMessage? get transientMessage;

  BulkActivity? get activeBulkActivity;

  List<StarredSender> get starredSenders;

  /// Email id to when its reminder fires.
  Map<String, DateTime> get reminders;

  WorkingHours? get workingHours;

  bool get isOutOfOffice;

  String get customStatusMessage;

  Presence get currentPresence;

  String get currentUserMail;

  /// The signed-in user's mail domain, or null before `/me` has loaded.
  String? get currentUserDomain;

  /// Every attendable meeting in the agenda window, in start order.
  List<Meeting> get agendaMeetings;

  /// Every meeting known: today's, the agenda's, invite referents and the
  /// conflict reference pool.
  List<Meeting> get allKnownMeetings;

  Meeting? currentMeeting(DateTime referenceDate);

  List<Meeting> remainingLaterToday(DateTime referenceDate);

  Meeting? meetingWithId(String id);

  /// The meeting [email] invites to.
  Meeting? meetingMatching(Email email);

  bool isStarred(Email email);

  bool isStarredName(String displayName);

  /// People to complete a typed recipient from, likeliest first.
  List<AddressBookEntry> recipientSuggestions();

  /// True when [email] comes from a domain other than the mailbox's own.
  bool isExternalSender(Email email);

  /// The account that owns the item, or null when this workday is a single
  /// account's own.
  String? accountIdOfEmail(String emailId);

  String? accountIdOfChat(ChatMessage chat);

  String? accountIdOfMeeting(String meetingId);

  // Actions on one email

  Future<void> markRead(String emailId);

  Future<void> markUnread(Email email);

  Future<void> setFlagged(String emailId, {required bool flagged});

  Future<void> archiveEmail(Email email);

  Future<void> deleteEmail(Email email);

  Future<void> moveEmail(Email email, MailFolder folder);

  Future<EmailContent> fetchEmailContent(String emailId);

  Future<Uint8List> downloadAttachment(String emailId, String attachmentId);

  Future<void> star(Email email);

  /// Unstars [email]'s sender in the account that holds [email].
  Future<void> unstarSenderOf(Email email);

  Future<void> remind(Email email, DateTime date);

  Future<void> cancelReminder(String emailId);

  Future<void> setEmailReadFromBrowse(
    String emailId, {
    required bool isRead,
    required bool wasUnread,
  });

  Future<void> setEmailFlaggedFromBrowse(
    String emailId, {
    required bool flagged,
  });

  Future<void> replyAllToEmail(
    String emailId,
    String comment, {
    List<OutgoingAttachment> attachments,
  });

  Future<void> forwardEmail(
    String emailId,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments,
  });

  /// The folders [email] can be moved to, which are those of its account.
  Future<List<MailFolder>> mailFoldersFor(Email email);

  // Actions on one chat

  Future<void> markChatRead(ChatMessage chat);

  Future<void> markChatUnread(ChatMessage chat);

  Future<void> setChatReadFromBrowse(ChatMessage chat, {required bool isRead});

  Future<ChatThread> fetchChatThread(String chatId);

  Future<void> sendChatMessage(String chatId, String content);

  // Actions on one meeting

  Future<void> respondToMeeting(MeetingResponse response, {String? meetingId});

  Future<void> deleteMeeting(String meetingId);

  // Starred senders

  Future<void> starSender({
    required String displayName,
    required String address,
  });

  Future<void> unstar(String address);

  // Bulk actions

  Future<void> markAllVisibleRead();

  Future<void> markOtherInboxRead();

  Future<void> markMeetingNoticesRead();

  Future<void> markMailingListsRead();

  Future<void> markExternalSendersRead();

  Future<void> markAllFromSenderRead(String address);

  Future<void> markAllWithSubjectRead(String subject);

  Future<void> setFlaggedAllVisible({required bool flagged});

  Future<void> markTodayUnread();

  Future<void> markFlaggedUnread();

  Future<void> markTodayChatsUnread();

  // Lists

  Future<void> refreshAgenda({int days});

  Future<List<Email>> recentInbox({DateTime? before});

  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChats({Uri? after});

  Future<List<Email>> searchEmails(String query);

  Future<void> loadWorkingHours();

  // Banners

  Future<void> performUndo();

  void dismissUndo();

  void showTransientMessage(String text, TransientKind kind);

  void dismissTransientMessage();
}
