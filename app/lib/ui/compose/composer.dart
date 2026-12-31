// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../summary/summary_theme.dart';
import 'composer_attachments.dart';
import 'recipient_field.dart';
import 'send_failure.dart';

/// The channel a message goes out on.
enum ComposerMode { email, chat }

/// What the message is for. A composer opens with one of [NewMessage],
/// [ReplyEmail], [Forward] or [ReplyChat]; a [ReplyEmail] composer switched
/// to chat sends as [EmailToChat].
sealed class ComposerIntent {
  const ComposerIntent();
}

final class NewMessage extends ComposerIntent {
  const NewMessage();
}

final class ReplyEmail extends ComposerIntent {
  const ReplyEmail(this.emailId);
  final String emailId;
}

final class Forward extends ComposerIntent {
  const Forward(this.emailId);
  final String emailId;
}

final class ReplyChat extends ComposerIntent {
  const ReplyChat(this.chatId);
  final String chatId;
}

final class EmailToChat extends ComposerIntent {
  const EmailToChat(this.emailId);
  final String emailId;
}

/// An account a new message or meeting can go from.
typedef SenderAccount = ({String id, String label});

/// What the composer says about the message being replied to or forwarded.
class ComposerContext {
  const ComposerContext({
    this.senderName = '',
    this.senderAddress,
    this.subject = '',
    this.othersCount = 0,
  });

  final String senderName;

  /// The email sender's address, which an email reply switched to chat is
  /// sent to.
  final String? senderAddress;
  final String subject;

  /// Others on a reply-all or in a group chat besides the sender.
  final int othersCount;
}

/// What the user composed, ready to send. [to] is empty for a same-channel
/// reply, whose recipient is the thread. For [EmailToChat], [to] holds the
/// sender and [body] already starts with the one-line `Re: <subject>`
/// reference. [cc], [bcc], [subject] and [attachments] are empty for chat.
/// [sender] is the account a new message goes from.
class ComposerResult {
  const ComposerResult({
    required this.mode,
    required this.intent,
    required this.to,
    required this.cc,
    required this.bcc,
    required this.subject,
    required this.body,
    required this.attachments,
    this.sender,
  });

  final ComposerMode mode;
  final ComposerIntent intent;
  final List<String> to;
  final List<String> cc;
  final List<String> bcc;
  final String subject;
  final String body;
  final List<OutgoingAttachment> attachments;
  final String? sender;
}

/// The one composer for every outgoing message. Needs a bounded height: the
/// body takes the space the fields leave. A failed [onSend] keeps everything
/// typed and shows an error line; a successful one leaves closing to the
/// caller.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.onSend,
    required this.onClose,
    this.intent = const NewMessage(),
    this.context = const ComposerContext(),
    this.suggestions = const [],
    this.userDomain,
    this.attachmentPicker,
    this.senders,
    this.initialSender,
    this.onSenderChanged,
  });

  final ComposerIntent intent;
  final ComposerContext context;
  final List<AddressBookEntry> suggestions;

  /// The signed-in user's mail domain, for the off-organization warning.
  final String? userDomain;
  final Future<void> Function(ComposerResult result) onSend;
  final VoidCallback onClose;

  /// Defaults to the system file dialog.
  final AttachmentPicker? attachmentPicker;

  /// The accounts a new message can go from; with two or more the composer
  /// offers a choice, starting at [initialSender].
  final List<SenderAccount>? senders;
  final String? initialSender;
  final ValueChanged<String>? onSenderChanged;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _to = TextEditingController();
  final _cc = TextEditingController();
  final _bcc = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  late ComposerMode _mode = switch (widget.intent) {
    NewMessage() || ReplyChat() => ComposerMode.chat,
    _ => ComposerMode.email,
  };
  late String? _sender = widget.initialSender;
  final _attachments = <OutgoingAttachment>[];
  bool _showCcBcc = false;
  bool _isSending = false;
  String? _error;

  ComposerIntent get _intent => widget.intent;
  bool get _isReply => _intent is ReplyEmail || _intent is ReplyChat;
  bool get _isForward => _intent is Forward;
  bool get _showToggle => _intent is NewMessage || _intent is ReplyEmail;
  bool get _offersSender =>
      _intent is NewMessage && (widget.senders?.length ?? 0) > 1;
  bool get _emailFieldsShown =>
      _intent is NewMessage && _mode == ComposerMode.email;
  bool get _attachmentsAllowed => _isForward || _mode == ComposerMode.email;
  bool get _isEmailToChat =>
      _intent is ReplyEmail && _mode == ComposerMode.chat;

  int get _attachmentBytes =>
      _attachments.fold(0, (sum, a) => sum + a.bytes.length);
  bool get _overLimit => _attachmentBytes > OutgoingAttachment.maxTotalBytes;

  @override
  void initState() {
    super.initState();
    for (final controller in [_to, _cc, _bcc, _subject, _body]) {
      controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    for (final controller in [_to, _cc, _bcc, _subject, _body]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _refresh() => setState(() {});

  bool _isBlank(TextEditingController controller) =>
      controller.text.trim().isEmpty;

  bool get _ccBccVisible => _showCcBcc || !_isBlank(_cc) || !_isBlank(_bcc);

  String _listPhrase(AppLocalizations l10n, List<String> items) =>
      switch (items.length) {
        0 => '',
        1 => items[0],
        2 => l10n.composeListTwo(items[0], items[1]),
        _ => l10n.composeListMany(
          items.sublist(0, items.length - 1).join(', '),
          items.last,
        ),
      };

  List<String> get _offOrgAddresses {
    if (_mode != ComposerMode.chat) return const [];
    final raw = switch (_intent) {
      NewMessage() => _to.text,
      ReplyEmail() => widget.context.senderAddress ?? '',
      _ => '',
    };
    return EmailAddressValidation.offDomainRecipients(
      raw,
      orgDomain: widget.userDomain,
    );
  }

  Future<void> _attach() async {
    final l10n = AppLocalizations.of(context);
    final picked = await (widget.attachmentPicker ?? pickAttachments)();
    if (!mounted) return;
    setState(() {
      _attachments.addAll(picked.added);
      if (picked.failed.isNotEmpty) {
        _error = l10n.composeAttachReadFailed(picked.failed.join(', '));
      }
    });
  }

  Future<void> _send() async {
    final l10n = AppLocalizations.of(context);
    final result = _validated(l10n);
    if (result == null) return;
    setState(() {
      _isSending = true;
      _error = null;
    });
    String? failure;
    try {
      await widget.onSend(result);
    } catch (error) {
      final offOrg = _offOrgAddresses;
      failure = offOrg.isNotEmpty
          ? l10n.composeErrorChatFailed(_listPhrase(l10n, offOrg))
          : sendFailureText(l10n, error);
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _error = failure;
    });
  }

  /// The result to send, or null after putting the reason in [_error].
  ComposerResult? _validated(AppLocalizations l10n) {
    void fail(String message) => setState(() => _error = message);

    final body = _body.text;
    final isChat = _mode == ComposerMode.chat;
    final attachments = _attachmentsAllowed
        ? List.of(_attachments)
        : <OutgoingAttachment>[];

    if (_isReply) {
      if (body.trim().isEmpty) {
        fail(l10n.composeErrorNoMessage);
        return null;
      }
      final address = widget.context.senderAddress ?? '';
      if (_isEmailToChat && address.isEmpty) {
        fail(l10n.composeErrorNoRecipient);
        return null;
      }
      final emailIntent = _intent;
      return ComposerResult(
        mode: _mode,
        intent: switch (emailIntent) {
          ReplyEmail(:final emailId) when isChat => EmailToChat(emailId),
          _ => emailIntent,
        },
        to: _isEmailToChat ? [address] : const [],
        cc: const [],
        bcc: const [],
        subject: '',
        body: _isEmailToChat ? 'Re: ${widget.context.subject}\n\n$body' : body,
        attachments: attachments,
      );
    }

    final to = EmailAddressValidation.parseList(_to.text);
    final cc = _emailFieldsShown
        ? EmailAddressValidation.parseList(_cc.text)
        : (valid: <String>[], invalid: <String>[]);
    final bcc = _emailFieldsShown
        ? EmailAddressValidation.parseList(_bcc.text)
        : (valid: <String>[], invalid: <String>[]);
    final invalid = [...to.invalid, ...cc.invalid, ...bcc.invalid];
    if (invalid.isNotEmpty) {
      fail(l10n.composeErrorInvalidAddress(invalid.join(', ')));
      return null;
    }
    if (to.valid.isEmpty) {
      fail(l10n.composeErrorNoRecipient);
      return null;
    }
    if (isChat && body.trim().isEmpty) {
      fail(l10n.composeErrorNoMessage);
      return null;
    }
    return ComposerResult(
      mode: _mode,
      intent: _intent,
      to: to.valid,
      cc: cc.valid,
      bcc: bcc.valid,
      subject: _emailFieldsShown ? _subject.text.trim() : '',
      body: body,
      attachments: attachments,
      sender: _sender,
    );
  }

  void _chooseSender(String? id) {
    if (id == null || id == _sender) return;
    setState(() => _sender = id);
    widget.onSenderChanged?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final divider = Divider(height: 1, color: theme.dividerColor);
    final enabled = !_isSending;
    final warningStyle = theme.textTheme.bodySmall?.copyWith(
      color: Brand.warning,
    );
    final notice = _chatDropNotice(l10n);
    final offOrg = _offOrgAddresses;
    final attachmentNotice = !_attachmentsAllowed && _attachments.isNotEmpty
        ? l10n.composeAttachChatNotice
        : _overLimit
        ? l10n.composeAttachTooBig(
            byteSizeLabel(OutgoingAttachment.maxTotalBytes),
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, enabled),
        divider,
        if (_showToggle) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<ComposerMode>(
              segments: [
                ButtonSegment(
                  value: ComposerMode.chat,
                  label: Text(l10n.composeChannelChat),
                ),
                ButtonSegment(
                  value: ComposerMode.email,
                  label: Text(l10n.composeChannelEmail),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: enabled
                  ? (selection) => setState(() => _mode = selection.first)
                  : null,
            ),
          ),
          divider,
        ],
        if (_offersSender) ...[_senderField(context, l10n, enabled), divider],
        ..._fields(context, l10n, enabled, divider),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(
              notice,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.mutedColor,
              ),
            ),
          ),
        if (_attachmentsAllowed || _attachments.isNotEmpty) ...[
          ComposerAttachments(
            attachments: _attachments,
            notice: attachmentNotice,
            onAttach: _attachmentsAllowed && enabled ? _attach : null,
            onRemove: (a) => setState(() => _attachments.remove(a)),
          ),
          divider,
        ],
        if (offOrg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Text(
              l10n.composeOffOrgWarning(
                _listPhrase(l10n, offOrg),
                offOrg.length,
              ),
              style: warningStyle,
            ),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: TextField(
              key: const ValueKey('body'),
              controller: _body,
              enabled: enabled,
              autofocus: _isReply,
              expands: true,
              maxLines: null,
              minLines: null,
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: l10n.composeBodyHint,
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Text(_error!, style: warningStyle),
          ),
      ],
    );
  }

  Widget _header(BuildContext context, bool enabled) {
    final l10n = AppLocalizations.of(context);
    final title = _isForward
        ? l10n.emailForward
        : _isReply
        ? l10n.emailReply
        : _mode == ComposerMode.chat
        ? l10n.composeTitleNewChat
        : l10n.composeTitleNewMessage;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          TextButton(
            onPressed: enabled ? widget.onClose : null,
            child: Text(l10n.cancel),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (_isSending)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            FilledButton(
              onPressed: _attachmentsAllowed && _overLimit ? null : _send,
              child: Text(l10n.composeSend),
            ),
        ],
      ),
    );
  }

  Widget _senderField(
    BuildContext context,
    AppLocalizations l10n,
    bool enabled,
  ) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        Text(
          l10n.fromAccount,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: context.mutedColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButton<String>(
            value: _sender,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            items: [
              for (final sender in widget.senders!)
                DropdownMenuItem(value: sender.id, child: Text(sender.label)),
            ],
            onChanged: enabled ? _chooseSender : null,
          ),
        ),
      ],
    ),
  );

  List<Widget> _fields(
    BuildContext context,
    AppLocalizations l10n,
    bool enabled,
    Widget divider,
  ) {
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.mutedColor);
    Widget line(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Text(text, style: muted, maxLines: 2),
    );
    Widget recipients(
      String label,
      TextEditingController controller, {
      Widget? trailing,
      bool autofocus = false,
    }) => RecipientField(
      key: ValueKey(label),
      label: label,
      controller: controller,
      suggestions: widget.suggestions,
      enabled: enabled,
      autofocus: autofocus,
      trailing: trailing,
    );

    final reply = widget.context;
    switch (_intent) {
      case ReplyEmail():
        return [
          line(
            _mode == ComposerMode.chat
                ? l10n.composeNewChatWith(reply.senderName)
                : l10n.composeReplyingToEmail(
                    reply.senderName,
                    reply.othersCount,
                  ),
          ),
          divider,
        ];
      case ReplyChat():
        return [
          line(l10n.composeReplyingInChat(reply.senderName, reply.othersCount)),
          divider,
        ];
      case Forward():
        return [
          line(
            l10n.composeForwarding(
              reply.subject.isEmpty ? l10n.composeNoSubject : reply.subject,
            ),
          ),
          divider,
          recipients(l10n.composeTo, _to, autofocus: true),
          divider,
        ];
      case NewMessage() || EmailToChat():
        return [
          recipients(
            l10n.composeTo,
            _to,
            autofocus: true,
            trailing: _emailFieldsShown
                ? IconButton(
                    tooltip: _ccBccVisible
                        ? l10n.composeHideCcBcc
                        : l10n.composeShowCcBcc,
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      _ccBccVisible ? Icons.expand_less : Icons.expand_more,
                    ),
                    onPressed: () =>
                        setState(() => _showCcBcc = !_ccBccVisible),
                  )
                : null,
          ),
          if (_emailFieldsShown) ...[
            if (_ccBccVisible) ...[
              recipients(l10n.composeCc, _cc),
              recipients(l10n.composeBcc, _bcc),
            ],
            Padding(
              key: ValueKey(l10n.composeSubject),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Text(
                    l10n.composeSubject,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: context.mutedColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _subject,
                      enabled: enabled,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          divider,
        ];
    }
  }

  String? _chatDropNotice(AppLocalizations l10n) {
    if (_intent is! NewMessage || _mode != ComposerMode.chat) return null;
    final dropped = [
      if (!_isBlank(_subject)) l10n.composeSubject,
      if (!_isBlank(_cc)) l10n.composeCc,
      if (!_isBlank(_bcc)) l10n.composeBcc,
    ];
    if (dropped.isEmpty) return null;
    return l10n.composeChatDropNotice(_listPhrase(l10n, dropped));
  }
}
