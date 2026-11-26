// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../summary/summary_theme.dart';

/// A Teams chat opened for reading: the transcript back to the user's last
/// message, with their own messages on the right. The last message shows at
/// once; the earlier run loads in above it, and a failed load leaves just
/// the last message.
class ChatPreview extends StatefulWidget {
  const ChatPreview({
    super.key,
    required this.chat,
    required this.loadThread,
    required this.now,
    required this.onReply,
    required this.onMarkUnread,
    required this.onOpenInTeams,
    this.solarClock,
  });

  final ChatMessage chat;
  final Future<ChatThread> Function() loadThread;
  final DateTime now;
  final SolarClock? solarClock;

  /// Reply and Mark unread are offered only for a chat with a [ChatMessage.chatId].
  final VoidCallback onReply;
  final VoidCallback onMarkUnread;
  final VoidCallback onOpenInTeams;

  @override
  State<ChatPreview> createState() => _ChatPreviewState();
}

class _ChatPreviewState extends State<ChatPreview> {
  ChatThread? _thread;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ChatPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chat.id != widget.chat.id) {
      setState(() {
        _thread = null;
        _failed = false;
      });
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.chat.id;
    try {
      final thread = await widget.loadThread();
      if (!mounted || widget.chat.id != id) return;
      setState(() => _thread = thread);
    } catch (_) {
      if (!mounted || widget.chat.id != id) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chat = widget.chat;
    final divider = Divider(height: 1, color: Theme.of(context).dividerColor);
    final canAct = chat.chatId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chat.topic.isNotEmpty || chat.otherParticipants.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: _header(context),
          ),
          divider,
        ],
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: _transcript(context),
          ),
        ),
        divider,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              if (canAct)
                IconButton(
                  tooltip: l10n.chatMarkUnread,
                  icon: const Icon(Icons.mark_chat_unread_outlined),
                  onPressed: widget.onMarkUnread,
                ),
              const Spacer(),
              IconButton(
                tooltip: l10n.chatOpenInTeams,
                icon: const Icon(Icons.open_in_new),
                onPressed: widget.onOpenInTeams,
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: canAct ? widget.onReply : null,
                icon: const Icon(Icons.reply, size: 18),
                label: Text(l10n.chatReply),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final chat = widget.chat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (chat.topic.isNotEmpty)
          Text(
            chat.topic,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        if (chat.otherParticipants.isNotEmpty)
          Text(
            l10n.chatWithParticipants(chat.otherParticipants.join(', ')),
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.mutedColor,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }

  Widget _transcript(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.mutedColor);
    final thread = _thread;
    if (thread == null || thread.messages.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (thread == null && !_failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(l10n.chatLoadingEarlier, style: muted),
                ],
              ),
            ),
          if (widget.chat.preview.isEmpty)
            Text(
              l10n.previewNoBody,
              style: muted?.copyWith(fontStyle: FontStyle.italic),
            )
          else
            SelectableText(widget.chat.preview),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (thread.hasMore)
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: widget.onOpenInTeams,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.open_in_new,
                      size: 14,
                      color: context.accentColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.chatEarlierInTeams,
                      style: muted?.copyWith(color: context.accentColor),
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (var i = 0; i < thread.messages.length; i++)
          _MessageRow(
            message: thread.messages[i],
            showSender: _startsRun(thread.messages, i),
            now: widget.now,
            solarClock: widget.solarClock,
          ),
      ],
    );
  }

  bool _startsRun(List<ChatThreadMessage> messages, int index) {
    if (index == 0) return true;
    final message = messages[index];
    final previous = messages[index - 1];
    if (message.isFromMe != previous.isFromMe) return true;
    return !message.isFromMe && message.from != previous.from;
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    required this.message,
    required this.showSender,
    required this.now,
    required this.solarClock,
  });

  final ChatThreadMessage message;
  final bool showSender;
  final DateTime now;
  final SolarClock? solarClock;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.mutedColor,
    );
    final mine = message.isFromMe;
    final hasExtra = message.hasImage || message.hasFile;
    final extraLabel = switch ((message.hasImage, message.hasFile)) {
      (true, true) => l10n.chatImageAndAttachmentNotShown,
      (true, false) => l10n.chatImageNotShown,
      _ => l10n.chatAttachmentNotShown,
    };
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(top: showSender ? 10 : 2),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: mine ? theme.colorScheme.surfaceContainerHigh : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: EdgeInsets.all(mine ? 8 : 0),
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showSender)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          mine ? l10n.chatYou : message.from,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: mine
                                ? context.accentColor
                                : context.mutedColor,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          relativeTime(
                            message.sent,
                            now: now,
                            clock: solarClock,
                          ),
                          style: muted,
                        ),
                      ],
                    ),
                  if (message.body.isNotEmpty)
                    SelectableText(message.body)
                  else if (!hasExtra)
                    Text(l10n.chatNoText),
                  if (hasExtra)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          message.hasImage && !message.hasFile
                              ? Icons.image_outlined
                              : Icons.attach_file,
                          size: 13,
                          color: context.mutedColor,
                        ),
                        const SizedBox(width: 5),
                        Text(extraLabel, style: muted),
                      ],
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
