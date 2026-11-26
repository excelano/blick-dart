// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

int _nextChatMessageNumber = 0;

/// The last message of a Teams chat, as one row in the chat list.
class ChatMessage {
  /// [id] distinguishes rows in a list; it defaults to a fresh value and is
  /// kept by [copyWith], so a row can change in place without reordering.
  ChatMessage({
    String? id,
    required this.chatId,
    required this.topic,
    required this.from,
    required this.preview,
    required this.sent,
    required this.otherParticipants,
    required this.webUrl,
    this.isRead = false,
  }) : id = id ?? 'chat-message-${_nextChatMessageNumber++}';

  final String id;

  /// Graph chat id (the thread, not the message); null for legacy chats,
  /// which cannot be replied to.
  final String? chatId;
  final String topic;
  final String from;
  final String preview;
  final DateTime sent;

  /// People in the thread besides the user and the sender; empty for 1:1 chats.
  final List<String> otherParticipants;

  /// Graph's `https://teams.microsoft.com/l/chat/...` URL, when it supplies one.
  final String? webUrl;

  /// Always false in the unread list; meaningful in the full chat browse.
  final bool isRead;

  ChatMessage copyWith({bool? isRead}) => ChatMessage(
    id: id,
    chatId: chatId,
    topic: topic,
    from: from,
    preview: preview,
    sent: sent,
    otherParticipants: otherParticipants,
    webUrl: webUrl,
    isRead: isRead ?? this.isRead,
  );
}

/// One message in a chat's recent transcript.
class ChatThreadMessage {
  const ChatThreadMessage({
    required this.id,
    required this.from,
    required this.isFromMe,
    required this.body,
    required this.sent,
    required this.hasImage,
    required this.hasFile,
  });

  final String id;
  final String from;
  final bool isFromMe;

  /// The message HTML reduced to plain text.
  final String body;
  final DateTime sent;

  /// The message carries an image that the plain text does not show.
  final bool hasImage;

  /// The message carries a non-image attachment.
  final bool hasFile;
}

/// A chat's transcript, oldest first, and whether older history was left off
/// because the run back to the user's last message exceeded the cap.
class ChatThread {
  const ChatThread({required this.messages, required this.hasMore});

  final List<ChatThreadMessage> messages;
  final bool hasMore;
}
