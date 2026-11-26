// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'menu_support.dart';

enum ChatAction { reply, markRead, markUnread, openInTeams, copyLink }

/// Reply needs a thread id and the Teams entries need a link, so legacy chats
/// without them get fewer entries.
Set<ChatAction> chatActionsFor(ChatMessage chat) => {
  if (chat.chatId != null) ChatAction.reply,
  if (chat.isRead) ChatAction.markUnread else ChatAction.markRead,
  if (chat.webUrl != null) ...{ChatAction.openInTeams, ChatAction.copyLink},
};

List<MenuEntry<ChatAction>> chatMenuEntries(
  AppLocalizations l10n,
  Set<ChatAction> actions,
) {
  MenuEntry<ChatAction>? item(ChatAction action, String label, IconData icon) =>
      actions.contains(action)
      ? MenuAction(value: action, label: label, icon: icon)
      : null;

  return tidyMenu([
    ?item(ChatAction.reply, l10n.chatReply, Icons.reply),
    ?item(
      ChatAction.markRead,
      l10n.chatMarkRead,
      Icons.mark_chat_read_outlined,
    ),
    ?item(
      ChatAction.markUnread,
      l10n.chatMarkUnread,
      Icons.mark_chat_unread_outlined,
    ),
    const MenuSeparator(),
    ?item(ChatAction.openInTeams, l10n.chatOpenInTeams, Icons.open_in_new),
    ?item(ChatAction.copyLink, l10n.chatCopyLink, Icons.copy),
  ]);
}

class ChatMenuButton extends StatelessWidget {
  const ChatMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
  });

  final Set<ChatAction> actions;
  final ValueChanged<ChatAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MoreMenuButton<ChatAction>(
      tooltip: l10n.moreActions,
      entries: chatMenuEntries(l10n, actions),
      onSelected: onSelected,
    );
  }
}
