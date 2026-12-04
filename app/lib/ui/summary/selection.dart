// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

/// What the detail pane, or a preview route, shows.
sealed class Selection {
  const Selection();

  String get key;

  /// This selection with the workday's current copy of its item, when the
  /// workday still holds it.
  Selection refreshed(Workday workday);

  /// The account [workday] finds holding the item; always null for one
  /// account's inbox.
  String? accountIdIn(Workday workday);

  bool _shownIn(Workday workday);

  /// Whether the item belongs to [workday]: an account of it owns the item,
  /// or the workday shows it.
  bool belongsTo(Workday workday) =>
      accountIdIn(workday) != null || _shownIn(workday);
}

final class EmailSelection extends Selection {
  const EmailSelection(this.email);

  final Email email;

  @override
  String get key => 'email-${email.id}';

  Email? _current(Workday workday) =>
      workday.summary?.emails.where((e) => e.id == email.id).firstOrNull;

  @override
  Selection refreshed(Workday workday) => switch (_current(workday)) {
    final current? => EmailSelection(current),
    null => this,
  };

  @override
  String? accountIdIn(Workday workday) => workday.accountIdOfEmail(email.id);

  @override
  bool _shownIn(Workday workday) => _current(workday) != null;
}

final class ChatSelection extends Selection {
  const ChatSelection(this.chat);

  final ChatMessage chat;

  @override
  String get key => 'chat-${chat.chatId ?? chat.id}';

  /// Chat rows get new ids on every refresh; the Teams chat id is stable.
  bool _sameChat(ChatMessage other) =>
      chat.chatId == null ? other.id == chat.id : other.chatId == chat.chatId;

  ChatMessage? _current(Workday workday) =>
      workday.summary?.chats.where(_sameChat).firstOrNull;

  @override
  Selection refreshed(Workday workday) => switch (_current(workday)) {
    final current? => ChatSelection(current),
    null => this,
  };

  @override
  String? accountIdIn(Workday workday) => workday.accountIdOfChat(chat);

  @override
  bool _shownIn(Workday workday) => _current(workday) != null;
}

final class MeetingSelection extends Selection {
  const MeetingSelection(this.meeting);

  final Meeting meeting;

  @override
  String get key => 'meeting-${meeting.id}';

  @override
  Selection refreshed(Workday workday) =>
      switch (workday.meetingWithId(meeting.id)) {
        final current? => MeetingSelection(current),
        null => this,
      };

  @override
  String? accountIdIn(Workday workday) =>
      workday.accountIdOfMeeting(meeting.id);

  @override
  bool _shownIn(Workday workday) => workday.meetingWithId(meeting.id) != null;
}

List<Email> withOpenEmail(List<Email> emails, Selection? selection) {
  if (selection is! EmailSelection) return emails;
  final opened = selection.email;
  if (emails.any((email) => email.id == opened.id)) return emails;
  final at = emails.indexWhere(
    (email) => email.received.isBefore(opened.received),
  );
  return [...emails]
    ..insert(at < 0 ? emails.length : at, opened.copyWith(isRead: true));
}

List<ChatMessage> withOpenChat(List<ChatMessage> chats, Selection? selection) {
  if (selection is! ChatSelection) return chats;
  if (chats.any(selection._sameChat)) return chats;
  final opened = selection.chat;
  final at = chats.indexWhere((chat) => chat.sent.isBefore(opened.sent));
  return [...chats]
    ..insert(at < 0 ? chats.length : at, opened.copyWith(isRead: true));
}

/// The chats and emails the summary lists, in its order, with the one
/// [selection] holds open kept in its place.
List<Selection> shownMessages(
  InboxSummary summary,
  Selection? selection, {
  required bool combined,
}) {
  final emails = withOpenEmail(summary.emails, selection);
  final chats = withOpenChat(summary.chats, selection);
  if (!combined) {
    return [
      for (final chat in chats) ChatSelection(chat),
      for (final email in emails) EmailSelection(email),
    ];
  }
  return [
    for (final item in InboxItem.merged(emails: emails, chats: chats))
      switch (item) {
        EmailItem(:final email) => EmailSelection(email),
        ChatItem(:final chat) => ChatSelection(chat),
      },
  ];
}

/// The message [step] places on from [selection] in [messages]: the first
/// when [selection] is not one of them, the first again before the first, and
/// null past the last.
Selection? stepFrom(List<Selection> messages, Selection? selection, int step) {
  final at = messages.indexWhere((message) => message.key == selection?.key);
  if (at < 0) return messages.firstOrNull;
  final next = at + step;
  if (next >= messages.length) return null;
  return messages[next < 0 ? 0 : next];
}
