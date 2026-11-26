// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'chat.dart';
import 'email.dart';

sealed class InboxItem {
  const InboxItem();

  String get id;
  DateTime get date;

  /// The emails and chats as one list, newest first.
  static List<InboxItem> merged({
    required List<Email> emails,
    required List<ChatMessage> chats,
  }) => [
    for (final email in emails) EmailItem(email),
    for (final chat in chats) ChatItem(chat),
  ]..sort((a, b) => b.date.compareTo(a.date));
}

class EmailItem extends InboxItem {
  const EmailItem(this.email);

  final Email email;

  @override
  String get id => 'email-${email.id}';

  @override
  DateTime get date => email.received;
}

class ChatItem extends InboxItem {
  const ChatItem(this.chat);

  final ChatMessage chat;

  @override
  String get id => 'chat-${chat.id}';

  @override
  DateTime get date => chat.sent;
}
