// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'graph_api.dart';

const _chatSelect = 'id,topic,webUrl,lastMessagePreview,viewpoint';
const _chatExpand = 'lastMessagePreview,members';
final _imageTag = RegExp('<img', caseSensitive: false);

mixin _ChatApi on _GraphApiBase {
  /// Posts a plain-text message into a chat thread.
  Future<void> sendChatMessage(String chatId, String content) async {
    await _http.post('/me/chats/$chatId/messages', {
      'body': {'contentType': 'text', 'content': content},
    });
  }

  /// Creates a chat and returns its id. [memberIdentities] are UPNs or AAD
  /// ids and must include the signed-in user, since Graph does not add the
  /// creator. Two members make a one-on-one chat, which is idempotent; more
  /// make a group.
  Future<String> createChat(List<String> memberIdentities) async {
    final chat = await _http.post('/chats', {
      'chatType': memberIdentities.length > 2 ? 'group' : 'oneOnOne',
      'members': [
        for (final identity in memberIdentities)
          {
            '@odata.type': '#microsoft.graph.aadUserConversationMember',
            'roles': ['owner'],
            'user@odata.bind':
                "https://graph.microsoft.com/v1.0/users('$identity')",
          },
      ],
    });
    return chat!['id'] as String;
  }

  /// Advances the user's `viewpoint.lastMessageReadDateTime` on the chat.
  /// Needs the identity [GraphApi.fetchUserId] reads.
  Future<void> markChatRead(String chatId) async {
    await _http.post('/chats/$chatId/markChatReadForUser', _chatUser());
  }

  /// Marks the chat's last message unread for the user; omitting
  /// `lastMessageReadDateTime` is how Graph is asked for that. Needs the
  /// identity [GraphApi.fetchUserId] reads.
  Future<void> markChatUnread(String chatId) async {
    await _http.post('/chats/$chatId/markChatUnreadForUser', _chatUser());
  }

  /// Ids of chats whose last message arrived today and are read now. The
  /// read state is filtered client-side, since Graph does not expose
  /// `viewpoint.lastMessageReadDateTime` to `$filter`.
  Future<List<String>> idsOfReadChatsToday() async {
    final today = startOfDay(_now());
    final tomorrow = wallClockAt(today, today.year, today.month, today.day + 1);
    final page = await _http.get(
      '/me/chats',
      query: {
        r'$select': 'id,lastMessagePreview,viewpoint',
        r'$expand': 'lastMessagePreview',
        r'$top': '50',
      },
    );
    final ids = <String>[];
    for (final chat in _items(page)) {
      final viewpoint = chat['viewpoint'] as Map?;
      final preview = chat['lastMessagePreview'] as Map?;
      if (viewpoint?['isHidden'] == true || preview == null) continue;
      final messageType = preview['messageType'] as String? ?? '';
      if (messageType.isNotEmpty && messageType != 'message') continue;
      final created = parseIso8601(preview['createdDateTime'] as String? ?? '');
      if (created == null ||
          created.isBefore(today) ||
          !created.isBefore(tomorrow)) {
        continue;
      }
      final lastRead = _lastRead(viewpoint);
      if (lastRead != null && !lastRead.isBefore(created)) {
        ids.add(chat['id'] as String);
      }
    }
    return ids;
  }

  /// Chats with unread activity: displayable, and a last message newer than
  /// the user's `viewpoint.lastMessageReadDateTime`. There is no age cutoff.
  /// A last message from the user is not skipped: Teams advances the read
  /// mark on send, and a skip would hide chats the user marked unread.
  Future<List<ChatMessage>> unreadChats() async {
    final page = await _http.get(
      '/me/chats',
      query: {r'$select': _chatSelect, r'$expand': _chatExpand, r'$top': '50'},
    );
    final messages = <ChatMessage>[];
    for (final chat in _items(page)) {
      final preview = chat['lastMessagePreview'] as Map?;
      final sent = parseIso8601(preview?['createdDateTime'] as String? ?? '');
      final sender = _sender(preview);
      final viewpoint = chat['viewpoint'] as Map?;
      if (preview == null ||
          sender == null ||
          !isUnreadChat(
            isHidden: viewpoint?['isHidden'] as bool?,
            messageType: preview['messageType'] as String? ?? '',
            hasSenderUser: true,
            sent: sent,
            lastRead: _lastRead(viewpoint),
          )) {
        continue;
      }
      messages.add(_chatMessage(chat, sent!, sender, isRead: false));
    }
    return messages;
  }

  /// Everyone in the user's 50 most recent chats whose address Graph gives,
  /// newest chat first and once per chat. The user is among them.
  Future<List<AddressBookEntry>> chatPartners() async {
    final page = await _http.get(
      '/me/chats',
      query: {
        r'$select': 'id,lastMessagePreview',
        r'$expand': _chatExpand,
        r'$top': '50',
      },
    );
    DateTime lastSent(Map<String, dynamic> chat) =>
        parseIso8601(
          (chat['lastMessagePreview'] as Map?)?['createdDateTime'] as String? ??
              '',
        ) ??
        DateTime.utc(0);
    final chats = _items(page)
      ..sort((a, b) => lastSent(b).compareTo(lastSent(a)));
    return [
      for (final chat in chats)
        for (final member in chat['members'] as List? ?? const [])
          if ((member as Map)['email'] case final String address)
            AddressBookEntry(
              name: member['displayName'] as String? ?? '',
              address: address,
            ),
    ];
  }

  /// Recent chats, read and unread, newest first.
  Future<List<ChatMessage>> recentChats() async =>
      (await recentChatsPage(null)).chats;

  /// One page of recent chats, newest first within the page, and the link to
  /// the next page; pass the previous page's link, or null for the first.
  Future<({List<ChatMessage> chats, Uri? nextLink})> recentChatsPage(
    Uri? nextLink,
  ) async {
    final page = nextLink != null
        ? await _http.getUrl(nextLink)
        : await _http.get(
            '/me/chats',
            query: {
              r'$select': _chatSelect,
              r'$expand': _chatExpand,
              r'$top': '50',
            },
          );
    final messages = <ChatMessage>[];
    for (final chat in _items(page)) {
      final preview = chat['lastMessagePreview'] as Map?;
      final sent = parseIso8601(preview?['createdDateTime'] as String? ?? '');
      final sender = _sender(preview);
      final viewpoint = chat['viewpoint'] as Map?;
      if (preview == null ||
          sender == null ||
          !isDisplayableChat(
            isHidden: viewpoint?['isHidden'] as bool?,
            messageType: preview['messageType'] as String? ?? '',
            hasSenderUser: true,
            sent: sent,
          )) {
        continue;
      }
      final lastRead = _lastRead(viewpoint);
      messages.add(
        _chatMessage(
          chat,
          sent!,
          sender,
          isRead: lastRead != null && !sent.isAfter(lastRead),
        ),
      );
    }
    messages.sort((a, b) => b.sent.compareTo(a.sent));
    final next = page['@odata.nextLink'] as String?;
    return (chats: messages, nextLink: next == null ? null : Uri.parse(next));
  }

  /// A chat's recent transcript: the run of messages back to the user's own
  /// last message, or [cap] messages, whichever comes first, oldest first.
  /// One request of 50, sorted here because Graph does not promise an order.
  Future<ChatThread> fetchChatThread(String chatId, {int cap = 20}) async {
    final page = await _http.get(
      '/chats/$chatId/messages',
      query: {r'$top': '50'},
    );
    final newestFirst = <(Map<String, dynamic>, DateTime)>[];
    for (final message in _items(page)) {
      final sent = parseIso8601(message['createdDateTime'] as String? ?? '');
      if (sent != null) newestFirst.add((message, sent));
    }
    newestFirst.sort((a, b) => b.$2.compareTo(a.$2));

    final collected = <ChatThreadMessage>[];
    var reachedMine = false;
    for (final (message, sent) in newestFirst) {
      final sender = _sender(message);
      if (message['messageType'] != 'message' || sender == null) continue;
      final isMine = sender['id'] == _userId;
      final content = (message['body'] as Map?)?['content'] as String? ?? '';
      final attachments = [
        for (final attachment in message['attachments'] as List? ?? const [])
          Klartext.isImageAttachment(
            mimeType: (attachment as Map)['contentType'] as String?,
            filename: attachment['name'] as String?,
          ),
      ];
      collected.add(
        ChatThreadMessage(
          id: message['id'] as String,
          from: sender['displayName'] as String? ?? '',
          isFromMe: isMine,
          body: Klartext.plainTextFromHtml(content),
          sent: sent,
          hasImage: _imageTag.hasMatch(content) || attachments.contains(true),
          hasFile: attachments.contains(false),
        ),
      );
      if (isMine) {
        reachedMine = true;
        break;
      }
      if (collected.length >= cap) break;
    }
    return ChatThread(
      messages: collected.reversed.toList(),
      hasMore: !reachedMine && collected.length >= cap,
    );
  }

  Map<String, Object> _chatUser() {
    if (_userId.isEmpty || _tenantId.isEmpty) {
      throw StateError('Call fetchUserId before marking a chat read or unread');
    }
    return {
      'user': {'id': _userId, 'tenantId': _tenantId},
    };
  }

  DateTime? _lastRead(Map? viewpoint) =>
      parseIso8601(viewpoint?['lastMessageReadDateTime'] as String? ?? '');

  /// The `from.user` of a message or preview, or null.
  Map? _sender(Map? message) => (message?['from'] as Map?)?['user'] as Map?;

  ChatMessage _chatMessage(
    Map<String, dynamic> chat,
    DateTime sent,
    Map sender, {
    required bool isRead,
  }) {
    final others = <String>[];
    for (final member in chat['members'] as List? ?? const []) {
      final userId = (member as Map)['userId'] as String?;
      final name = member['displayName'] as String?;
      if (userId == null || name == null || name.isEmpty) continue;
      if (userId == _userId || userId == sender['id']) continue;
      others.add(name);
    }
    final preview = chat['lastMessagePreview'] as Map;
    return ChatMessage(
      chatId: chat['id'] as String,
      topic: chat['topic'] as String? ?? '',
      from: sender['displayName'] as String? ?? '',
      preview: Klartext.plainTextFromHtml(
        (preview['body'] as Map?)?['content'] as String? ?? '',
      ),
      sent: sent,
      otherParticipants: others,
      webUrl: chat['webUrl'] as String?,
      isRead: isRead,
    );
  }
}
