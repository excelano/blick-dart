// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import 'chat_menu.dart';
import 'menu_support.dart';
import 'summary_theme.dart';

/// One Teams chat: sender, participants, and the topic or last message. The
/// mark-read button appears while the pointer is over the row.
class ChatRow extends StatefulWidget {
  const ChatRow({
    super.key,
    required this.chat,
    required this.now,
    required this.onTap,
    required this.onAction,
    this.solarClock,
    this.isStarred = false,
    this.accountLabel,
  });

  final ChatMessage chat;
  final DateTime now;
  final SolarClock? solarClock;
  final bool isStarred;

  /// The owning account's short name, shown while viewing all accounts.
  final String? accountLabel;
  final VoidCallback onTap;
  final ValueChanged<ChatAction> onAction;

  @override
  State<ChatRow> createState() => _ChatRowState();
}

class _ChatRowState extends State<ChatRow> {
  static const _participantsLineLimit = 95;

  bool _hovered = false;

  String? _participantsLine(AppLocalizations l10n) {
    final others = widget.chat.otherParticipants;
    if (others.isEmpty) return null;
    final joined = others.join(', ');
    if (joined.length <= _participantsLineLimit) {
      return l10n.chatWithParticipants(joined);
    }
    return l10n.chatWithParticipantsMore(
      others.take(2).join(', '),
      others.length - 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final chat = widget.chat;
    final muted = context.mutedColor;
    final participants = _participantsLine(l10n);
    final actions = chatActionsFor(chat);
    return ContextMenuRegion<ChatAction>(
      entries: chatMenuEntries(l10n, actions),
      onSelected: widget.onAction,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Semantics(
          button: true,
          label: l10n.teamsChatFrom(chat.from),
          child: InkWell(
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2, right: 10),
                    child: Icon(
                      chat.isRead
                          ? Icons.chat_bubble_outline
                          : Icons.forum_outlined,
                      size: 18,
                      color: chat.isRead ? muted : context.accentColor,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      chat.from,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyMedium?.copyWith(
                                        fontWeight: chat.isRead
                                            ? FontWeight.w400
                                            : FontWeight.w600,
                                        color: chat.isRead
                                            ? muted
                                            : context.strongTextColor,
                                      ),
                                    ),
                                  ),
                                  if (widget.isStarred) ...[
                                    const SizedBox(width: 6),
                                    Tooltip(
                                      message: l10n.starredSender,
                                      child: Icon(
                                        Icons.star,
                                        size: 14,
                                        color: context.accentColor,
                                      ),
                                    ),
                                  ],
                                  if (widget.accountLabel
                                      case final label?) ...[
                                    const SizedBox(width: 6),
                                    AccountTag(label: label),
                                  ],
                                ],
                              ),
                            ),
                            if (_hovered)
                              IconButton(
                                tooltip: chat.isRead
                                    ? l10n.emailMarkUnread
                                    : l10n.emailMarkRead,
                                iconSize: 16,
                                visualDensity: VisualDensity.compact,
                                color: muted,
                                onPressed: () => widget.onAction(
                                  chat.isRead
                                      ? ChatAction.markUnread
                                      : ChatAction.markRead,
                                ),
                                icon: Icon(
                                  chat.isRead
                                      ? Icons.mark_chat_unread_outlined
                                      : Icons.mark_chat_read_outlined,
                                ),
                              ),
                            Text(
                              relativeTime(
                                chat.sent,
                                now: widget.now,
                                clock: widget.solarClock,
                              ),
                              style: text.bodySmall?.copyWith(color: muted),
                            ),
                            ChatMenuButton(
                              actions: actions,
                              onSelected: widget.onAction,
                            ),
                          ],
                        ),
                        if (participants != null)
                          Text(
                            participants,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(color: muted),
                          ),
                        if (chat.topic.isNotEmpty)
                          Text(
                            chat.topic,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: context.strongTextColor),
                          )
                        else
                          Text(
                            truncate(chat.preview, maxLength: 200),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
