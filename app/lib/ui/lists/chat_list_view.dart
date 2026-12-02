// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../summary/chat_menu.dart';
import '../summary/chat_row.dart';
import 'browse_list_support.dart';

typedef ChatPage = ({List<ChatMessage> chats, Uri? nextLink});

/// The full-screen Teams chat list with Show older.
///
/// Mark read and unread show at once and are undone when [onChatAction]
/// throws. Opening a chat marks it read in the list once [onOpen] completes.
class ChatListView extends StatefulWidget {
  const ChatListView({
    super.key,
    required this.now,
    required this.loadPage,
    required this.isStarred,
    required this.hasStarredSenders,
    required this.onOpen,
    required this.onChatAction,
    required this.onClose,
    this.solarClock,
    this.accountLabelOf,
  });

  final DateTime now;
  final SolarClock? solarClock;

  /// The newest page when [after] is null, otherwise the page [after] points
  /// to.
  final Future<ChatPage> Function(Uri? after) loadPage;
  final bool Function(ChatMessage chat) isStarred;
  final bool hasStarredSenders;
  final Future<void> Function(ChatMessage chat) onOpen;
  final Future<void> Function(ChatMessage chat, ChatAction action) onChatAction;
  final VoidCallback onClose;

  /// The short name of the account a chat belongs to, for its tag while
  /// viewing all accounts.
  final String? Function(ChatMessage chat)? accountLabelOf;

  @override
  State<ChatListView> createState() => _ChatListViewState();
}

class _ChatListViewState extends State<ChatListView> {
  List<ChatMessage> _chats = [];
  Uri? _olderLink;
  bool _loaded = false;
  bool _failed = false;
  bool _loadingOlder = false;
  bool _olderFailed = false;
  bool _starredOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _starredFilterActive => _starredOnly && widget.hasStarredSenders;

  Future<void> _load() async {
    try {
      final page = await widget.loadPage(null);
      if (!mounted) return;
      setState(() {
        _chats = page.chats;
        _olderLink = page.nextLink;
        _loaded = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  Future<void> _loadOlder() async {
    final link = _olderLink;
    if (link == null || _loadingOlder) return;
    setState(() {
      _loadingOlder = true;
      _olderFailed = false;
    });
    try {
      final page = await widget.loadPage(link);
      if (!mounted) return;
      final known = {for (final chat in _chats) chat.chatId};
      setState(() {
        _chats = [
          ..._chats,
          for (final chat in page.chats)
            if (chat.chatId == null || !known.contains(chat.chatId)) chat,
        ]..sort((a, b) => b.sent.compareTo(a.sent));
        _olderLink = page.nextLink;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _olderFailed = true);
    }
    if (mounted) setState(() => _loadingOlder = false);
  }

  void _setRead(String id, bool isRead) => _chats = [
    for (final chat in _chats)
      if (chat.id == id) chat.copyWith(isRead: isRead) else chat,
  ];

  Future<void> _open(ChatMessage chat) async {
    await widget.onOpen(chat);
    if (!mounted) return;
    setState(() => _setRead(chat.id, true));
  }

  Future<void> _act(ChatMessage chat, ChatAction action) async {
    final readTarget = switch (action) {
      ChatAction.markRead => true,
      ChatAction.markUnread => false,
      _ => null,
    };
    if (readTarget != null) setState(() => _setRead(chat.id, readTarget));
    try {
      await widget.onChatAction(chat, action);
    } on Object {
      if (readTarget != null && mounted) {
        setState(() => _setRead(chat.id, !readTarget));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final starred = _starredFilterActive;
    final visible = starred
        ? [
            for (final chat in _chats)
              if (widget.isStarred(chat)) chat,
          ]
        : _chats;
    return BrowseScaffold(
      title: l10n.chats,
      onClose: widget.onClose,
      actions: [
        if (widget.hasStarredSenders)
          StarredFilterButton(
            selected: _starredOnly,
            onPressed: () => setState(() => _starredOnly = !_starredOnly),
          ),
      ],
      body: BrowseListContent<ChatMessage>(
        items: visible,
        isLoading: !_loaded,
        failed: _failed,
        failedText: l10n.chatsLoadFailed,
        emptyText: starred ? l10n.noStarredChats : l10n.noChats,
        builder: (chats) => ListView.builder(
          itemCount: chats.length + (_olderLink == null ? 0 : 1),
          itemBuilder: (context, index) {
            if (index == chats.length) {
              return ShowOlderRow(
                isLoading: _loadingOlder,
                failed: _olderFailed,
                onPressed: _loadOlder,
              );
            }
            final chat = chats[index];
            return ChatRow(
              key: ValueKey(chat.id),
              chat: chat,
              now: widget.now,
              solarClock: widget.solarClock,
              isStarred: widget.isStarred(chat),
              accountLabel: widget.accountLabelOf?.call(chat),
              onTap: () => _open(chat),
              onAction: (action) => _act(chat, action),
            );
          },
        ),
      ),
    );
  }
}
