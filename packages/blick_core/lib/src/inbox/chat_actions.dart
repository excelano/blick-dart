// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _ChatActions on _InboxCore {
  /// The chat read marks need the user and tenant id from `/me`.
  bool get _hasChatIdentity =>
      _graph.currentUserId.isNotEmpty && _graph.currentTenantId.isNotEmpty;

  /// Marks a chat read and drops it from the glance, putting it back in
  /// place if Graph refuses. A chat without a chat id cannot be marked.
  Future<void> markChatRead(ChatMessage chat) async {
    final chatId = chat.chatId;
    if (chatId == null || !_hasChatIdentity) return;
    final chats = _summary?.chats;
    final index = chats?.indexWhere((c) => c.chatId == chatId) ?? -1;
    if (index >= 0) {
      chats!.removeAt(index);
      _changed();
    }
    try {
      await _graph.markChatRead(chatId);
    } catch (error, stack) {
      if (index >= 0) _insertChat(chat);
      _rethrowSignIn(error, stack);
    }
  }

  /// Marks a chat unread and puts it on the glance in sent order.
  Future<void> markChatUnread(ChatMessage chat) async {
    final chatId = chat.chatId;
    if (chatId == null || !_hasChatIdentity) return;
    try {
      await _graph.markChatUnread(chatId);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return;
    }
    _insertChat(chat);
  }

  /// Every chat read today goes back to unread. Chats have no batch
  /// endpoint, so this is one call per chat. [onNothing] takes the note
  /// that there is nothing to mark in place of the banner.
  Future<void> markTodayChatsUnread({
    void Function(String note)? onNothing,
  }) async {
    if (!_hasChatIdentity) return;
    await _runBulkUnread(
      BulkActivity.todaysChats,
      onNothing: onNothing,
      nothing: 'No chats read today to mark unread.',
      failure: "Couldn't mark today's chats unread. Try again.",
      work: () async {
        final ids = await _graph.idsOfReadChatsToday();
        if (ids.isEmpty) return 0;
        await _forEachChat(ids, _graph.markChatUnread);
        await _refreshChats();
        _setCountedUndo(
          ids.length,
          (n) => 'Marked $n chat${n == 1 ? '' : 's'} unread',
          () async {
            await _forEachChat(ids, _graph.markChatRead);
            await _refreshChats();
          },
        );
        return ids.length;
      },
    );
  }

  /// Runs [mark] on each chat, carrying on past a failure.
  Future<void> _forEachChat(
    List<String> ids,
    Future<void> Function(String chatId) mark,
  ) async {
    for (final id in ids) {
      try {
        await mark(id);
      } catch (error, stack) {
        _rethrowSignIn(error, stack);
      }
    }
  }

  Future<void> _refreshChats() async {
    try {
      final chats = await _graph.unreadChats();
      final summary = _summary;
      if (summary == null) return;
      summary.chats = [...chats];
      _changed();
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
    }
  }

  /// Empty, and not a failure, before the user id is known: the unread
  /// test compares senders with it.
  Future<({List<ChatMessage> chats, bool failed})> _fetchChats({
    required bool userIdReady,
  }) async {
    if (!userIdReady) return (chats: <ChatMessage>[], failed: false);
    try {
      return (chats: await _graph.unreadChats(), failed: false);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return (chats: <ChatMessage>[], failed: true);
    }
  }

  void _insertChat(ChatMessage chat) {
    final chats = _summary?.chats;
    if (chats == null || chats.any((c) => c.chatId == chat.chatId)) return;
    _insertByDate(chats, chat, (c) => c.sent.isBefore(chat.sent));
    _changed();
  }

  /// The chat's recent transcript back to the user's last message.
  Future<ChatThread> fetchChatThread(String chatId) =>
      _graph.fetchChatThread(chatId);

  /// The transcript as plain text, oldest first, one "Sender: message" per
  /// entry.
  Future<String> chatThreadText(String chatId) async {
    final thread = await _graph.fetchChatThread(chatId);
    final lines = [
      for (final message in thread.messages)
        '${message.isFromMe ? 'You' : message.from}: '
            '${message.body.isEmpty ? '(no text)' : message.body}',
    ];
    return lines.isEmpty ? '(no messages)' : lines.join('\n\n');
  }

  /// Recent chats, read and unread, one page after [after] (null for the
  /// first).
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChats({
    Uri? after,
  }) => _graph.recentChatsPage(after);

  /// Unlike mail, every chat belongs on the glance, so one marked unread
  /// from browse is added when absent.
  Future<void> setChatReadFromBrowse(
    ChatMessage chat, {
    required bool isRead,
  }) async {
    final chatId = chat.chatId;
    if (chatId == null) {
      throw ArgumentError.value(chat, 'chat', 'has no chat id');
    }
    if (!_hasChatIdentity) {
      throw StateError('The signed-in user is not loaded yet');
    }
    if (isRead) {
      await _graph.markChatRead(chatId);
      _summary?.chats.removeWhere((c) => c.chatId == chatId);
      _changed();
    } else {
      await _graph.markChatUnread(chatId);
      _insertChat(chat.copyWith(isRead: false));
    }
  }

  /// Replies into a chat; replying handles it, so it leaves the glance.
  Future<void> sendChatMessage(String chatId, String content) async {
    await _graph.sendChatMessage(chatId, content);
    final chats = _summary?.chats;
    final index = chats?.indexWhere((c) => c.chatId == chatId) ?? -1;
    if (index < 0) return;
    chats!.removeAt(index);
    _changed();
  }

  /// Starts a chat with the user and [emails], which bind as user principal
  /// names, and posts [message] in it.
  Future<void> startChat(List<String> emails, String message) async {
    final selfId = _graph.currentUserId;
    if (selfId.isEmpty) {
      throw StateError('The signed-in user is not loaded yet');
    }
    final chatId = await _graph.createChat([selfId, ...emails]);
    await _graph.sendChatMessage(chatId, message);
  }
}
