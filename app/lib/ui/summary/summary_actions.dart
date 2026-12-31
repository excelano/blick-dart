// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:io';

import 'package:blick_core/blick_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/phone_files.dart';
import '../../state/app_controller.dart';
import '../agenda/agenda_view.dart';
import '../compose/composer.dart';
import '../dialogs/move_to_folder_dialog.dart';
import '../lists/chat_list_view.dart';
import '../lists/email_list_view.dart';
import '../meeting/conflict_dialog.dart';
import '../meeting/new_meeting_form.dart';
import '../settings/settings_screen.dart';
import 'bulk_actions_menu.dart';
import 'chat_menu.dart';
import 'detail_pane.dart';
import 'email_menu.dart';
import 'meeting_menu.dart';
import 'selection.dart';
import 'status_message_dialog.dart';

/// What every row, menu and screen of the summary does, through the
/// controller's [AppController.run] and [AppController.guard].
class SummaryActions {
  const SummaryActions(this.controller);

  final AppController controller;

  Workday get _workday => controller.workday!;

  Future<void> _run(Future<void> Function(Workday workday) action) =>
      controller.run(action);

  bool get _viewingAll => controller.accounts.viewingAll;

  /// The tag of the account [accountId] while viewing all accounts; null
  /// otherwise, and for an item no account was found to hold.
  String? tagFor(String? accountId) => accountId == null || !_viewingAll
      ? null
      : controller.accounts.labelFor(accountId);

  /// The open inbox of the account that holds the email [emailId]; null
  /// when no open account does, so no other account's identity shows in its
  /// place.
  Workday? _ownerOfEmail(String emailId) =>
      switch (controller.ownerOfEmail(emailId)) {
        final owner? => controller.inboxFor(owner),
        null => null,
      };

  /// The workday of the account [sender] a new message or meeting goes from;
  /// null when that account is not open, so no other account's identity
  /// shows in its place.
  Workday? _senderWorkday(String? sender) =>
      sender == null ? _workday : controller.inboxFor(sender);

  /// Reads the people to suggest from the account [id], or from the viewed
  /// one; a screen listening to [controller] shows them when they arrive.
  void _loadContacts(String? id) => unawaited(
    controller.runInbox(
      id ?? controller.accounts.viewed?.account.id,
      (inbox) => inbox.loadContacts(),
      byUser: false,
    ),
  );

  /// The user's address in the account that holds [email]; empty when no
  /// open account does.
  String userMailFor(Email email) =>
      _ownerOfEmail(email.id)?.currentUserMail ?? '';

  /// The tags of the accounts that star each address, while viewing all
  /// accounts.
  Map<String, List<String>> _starredSenderTags() {
    final tags = <String, List<String>>{};
    if (!_viewingAll) return tags;
    for (final (:session, :inbox) in controller.openInboxes) {
      final label = tagFor(session.account.id);
      if (label == null) continue;
      for (final sender in inbox.starredSenders) {
        tags.putIfAbsent(sender.address, () => []).add(label);
      }
    }
    return tags;
  }

  /// The accounts a new message or meeting can go from: every open one
  /// while viewing all accounts, else the viewed one.
  List<SenderAccount> get _senders => [
    for (final (:session, inbox: _) in controller.openInboxes)
      if (_viewingAll || identical(session, controller.accounts.viewed))
        (
          id: session.account.id,
          label:
              controller.accounts.labelFor(session.account.id) ??
              session.account.address,
        ),
  ];

  /// The last account a new message or meeting went from while it is one of
  /// [senders], else the first.
  String? _defaultSender(List<SenderAccount> senders) {
    final last = controller.settings.lastSenderAccount;
    return senders.any((sender) => sender.id == last)
        ? last
        : senders.firstOrNull?.id;
  }

  /// Runs [action] on the account [sender], and remembers it once sent.
  Future<void> _sendFrom(
    String? sender,
    Future<void> Function(Inbox inbox) action,
  ) async {
    await controller.guardInbox(sender, action);
    if (sender != null && sender != controller.settings.lastSenderAccount) {
      controller.settings.lastSenderAccount = sender;
    }
  }

  // Navigation

  Route<T> screenRoute<T>(
    Widget Function(BuildContext context) builder, {
    bool guardPop = false,
  }) => MaterialPageRoute(
    builder: (context) => ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: PopScope(
          canPop: !guardPop,
          child: ListenableBuilder(
            listenable: Listenable.merge([controller, controller.clock]),
            builder: (context, _) => controller.workday == null
                ? const SizedBox.shrink()
                : builder(context),
          ),
        ),
      ),
    ),
  );

  Future<T?> pushScreen<T>(
    BuildContext context,
    Widget Function(BuildContext context) builder, {
    bool guardPop = false,
  }) => Navigator.of(context).push<T>(screenRoute(builder, guardPop: guardPop));

  Route<void> previewRoute(
    Selection selection, {
    required VoidCallback onClose,
    required VoidCallback onDone,
  }) => screenRoute(
    (context) => PreviewScreen(
      selection: selection,
      actions: this,
      onClose: onClose,
      onDone: onDone,
    ),
  );

  /// A preview from a browsing list, which closes after an action that takes
  /// its item away.
  Future<void> pushPreview(BuildContext context, Selection selection) =>
      pushScreen<void>(context, (context) {
        void close() => Navigator.of(context).pop();
        return PreviewScreen(
          selection: selection,
          actions: this,
          onClose: close,
          onDone: close,
        );
      });

  void compose(
    BuildContext context, {
    ComposerIntent intent = const NewMessage(),
    ComposerContext composerContext = const ComposerContext(),
  }) {
    final senders = intent is NewMessage ? _senders : const <SenderAccount>[];
    var sender = _defaultSender(senders);
    switch (intent) {
      case NewMessage():
        _loadContacts(sender);
      case ReplyEmail(:final emailId) || Forward(:final emailId):
        _loadContacts(controller.ownerOfEmail(emailId));
      default:
    }
    unawaited(
      pushScreen<void>(
        context,
        guardPop: true,
        (context) => _ComposeScreen(
          controller: controller,
          builder: (context, setState) {
            final source = switch (intent) {
              NewMessage() => _senderWorkday(sender),
              ReplyEmail(:final emailId) ||
              Forward(:final emailId) => _ownerOfEmail(emailId),
              _ => _workday,
            };
            return Scaffold(
              body: SafeArea(
                child: Composer(
                  intent: intent,
                  context: composerContext,
                  suggestions: source?.recipientSuggestions() ?? const [],
                  userDomain: source?.currentUserDomain,
                  senders: senders,
                  initialSender: sender,
                  onSenderChanged: (id) {
                    setState(() => sender = id);
                    _loadContacts(id);
                  },
                  onClose: () => Navigator.of(context).pop(),
                  onSend: (result) async {
                    await _send(result);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _send(ComposerResult result) => switch (result.intent) {
    NewMessage() when result.mode == ComposerMode.chat => _sendFrom(
      result.sender,
      (inbox) => inbox.startChat(result.to, result.body),
    ),
    NewMessage() => _sendFrom(
      result.sender,
      (inbox) => inbox.sendNewEmail(
        subject: result.subject,
        body: result.body,
        to: result.to,
        cc: result.cc,
        bcc: result.bcc,
        attachments: result.attachments,
      ),
    ),
    ReplyEmail(:final emailId) => controller.guard(
      (workday) => workday.replyAllToEmail(
        emailId,
        result.body,
        attachments: result.attachments,
      ),
    ),
    Forward(:final emailId) => controller.guard(
      (workday) => workday.forwardEmail(
        emailId,
        result.body,
        result.to,
        attachments: result.attachments,
      ),
    ),
    ReplyChat(:final chatId) => controller.guard(
      (workday) => workday.sendChatMessage(chatId, result.body),
    ),
    EmailToChat(:final emailId) => controller.guardOwnerOfEmail(
      emailId,
      (inbox) => inbox.startChat(result.to, result.body),
    ),
  };

  void replyToEmail(BuildContext context, Email email) => compose(
    context,
    intent: ReplyEmail(email.id),
    composerContext: ComposerContext(
      senderName: email.from,
      senderAddress: email.fromAddress.isEmpty ? null : email.fromAddress,
      subject: email.subject,
      othersCount: _othersOnReply(email),
    ),
  );

  void forwardEmail(BuildContext context, Email email) => compose(
    context,
    intent: Forward(email.id),
    composerContext: ComposerContext(
      senderName: email.from,
      subject: email.subject,
    ),
  );

  void replyToChat(BuildContext context, ChatMessage chat) {
    final chatId = chat.chatId;
    if (chatId == null) return;
    compose(
      context,
      intent: ReplyChat(chatId),
      composerContext: ComposerContext(
        senderName: chat.from,
        subject: chat.topic,
        othersCount: chat.otherParticipants.length > 1
            ? chat.otherParticipants.length - 1
            : 0,
      ),
    );
  }

  /// Everyone a reply-all reaches besides the sender and the user.
  int _othersOnReply(Email email) {
    final skip = {
      email.fromAddress.toLowerCase(),
      userMailFor(email).toLowerCase(),
    };
    return {
      for (final recipient in [...email.toRecipients, ...email.ccRecipients])
        recipient.address.toLowerCase(),
    }.difference(skip).where((address) => address.isNotEmpty).length;
  }

  void openSettings(BuildContext context) {
    unawaited(_run((workday) => workday.loadWorkingHours()));
    unawaited(
      pushScreen<void>(
        context,
        (context) => SettingsScreen(
          settings: controller.settings,
          accounts: controller.accounts,
          starredSenders: _workday.starredSenders,
          starredSenderTags: _starredSenderTags(),
          workingHoursSummary: _viewingAll
              ? null
              : _workday.workingHours?.summary(),
          onStar: (sender) => unawaited(
            _run(
              (workday) => workday.starSender(
                displayName: sender.displayName,
                address: sender.address,
              ),
            ),
          ),
          onUnstar: (address) =>
              unawaited(_run((workday) => workday.unstar(address))),
          onRemoveAccount: (id) => unawaited(controller.removeAccount(id)),
          onQuit: controller.onQuit,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  void openAgenda(BuildContext context) => unawaited(
    pushScreen<void>(context, (context) => _AgendaScreen(actions: this)),
  );

  void openNewMeeting(BuildContext context) {
    final senders = _senders;
    var sender = _defaultSender(senders);
    _loadContacts(sender);
    unawaited(
      pushScreen<void>(
        context,
        (context) => _ComposeScreen(
          controller: controller,
          builder: (context, setState) {
            final source = _senderWorkday(sender);
            return NewMeetingForm(
              now: controller.clock.value,
              currentUserMail: source?.currentUserMail ?? '',
              suggestions: source?.recipientSuggestions() ?? const [],
              senders: senders,
              initialSender: sender,
              onSenderChanged: (id) {
                setState(() => sender = id);
                _loadContacts(id);
              },
              loadAvailability: (attendees, start, end) =>
                  controller.guardInbox(
                    sender,
                    (inbox) =>
                        inbox.freeBusy(attendees, start: start, end: end),
                  ),
              onCreate: (request) => _sendFrom(
                request.sender,
                (inbox) => inbox.scheduleMeeting(
                  subject: request.subject,
                  notes: request.notes,
                  start: request.start,
                  end: request.end,
                  attendees: request.attendees,
                  teams: true,
                ),
              ),
              onClose: () => Navigator.of(context).pop(),
            );
          },
        ),
      ),
    );
  }

  void openEmailList(BuildContext context) => unawaited(
    pushScreen<void>(
      context,
      (context) => EmailListView(
        now: controller.clock.value,
        solarClock: controller.solarClock,
        search: (query) =>
            controller.guard((workday) => workday.searchEmails(query)),
        loadPage: (before) =>
            controller.guard((workday) => workday.recentInbox(before: before)),
        loadFolders: (email) =>
            controller.guard((workday) => workday.mailFoldersFor(email)),
        isStarred: _workday.isStarred,
        hasStarredSenders: _workday.starredSenders.isNotEmpty,
        reminders: _workday.reminders,
        meetingFor: _workday.meetingMatching,
        accountLabelOf: (email) => tagFor(_workday.accountIdOfEmail(email.id)),
        onOpen: (email) => pushPreview(context, EmailSelection(email)),
        onEmailAction: (email, action) =>
            _browseEmailAction(context, email, action),
        onMoveEmail: (email, folder) =>
            controller.guard((workday) => workday.moveEmail(email, folder)),
        onRemind: (email, _, at) =>
            unawaited(_run((workday) => workday.remind(email, at))),
        onRsvp: (email, response) => respondToInvite(email, response),
        onClose: () => Navigator.of(context).pop(),
      ),
    ),
  );

  void openChatList(BuildContext context) => unawaited(
    pushScreen<void>(
      context,
      (context) => ChatListView(
        now: controller.clock.value,
        solarClock: controller.solarClock,
        loadPage: (after) =>
            controller.guard((workday) => workday.recentChats(after: after)),
        isStarred: (chat) => _workday.isStarredName(chat.from),
        accountLabelOf: (chat) => tagFor(_workday.accountIdOfChat(chat)),
        hasStarredSenders: _workday.starredSenders.isNotEmpty,
        onOpen: (chat) => pushPreview(context, ChatSelection(chat)),
        onChatAction: (chat, action) =>
            _browseChatAction(context, chat, action),
        onClose: () => Navigator.of(context).pop(),
      ),
    ),
  );

  void editStatusMessage(BuildContext context) => unawaited(
    showStatusMessageDialog(
      context,
      initialMessage: _workday.customStatusMessage,
      onSave: (text) => unawaited(controller.setStatusMessage(text)),
      onClear: () => unawaited(controller.setStatusMessage('')),
    ),
  );

  // Presence

  void setPresence(Presence presence) =>
      unawaited(controller.setPresence(presence));

  void toggleOutOfOffice() => unawaited(controller.toggleOutOfOffice());

  // Meetings

  void join(Meeting meeting) {
    _openText(meeting.joinUrl);
  }

  void respond(Meeting meeting, MeetingResponse response) => unawaited(
    _run(
      (workday) => workday.respondToMeeting(response, meetingId: meeting.id),
    ),
  );

  void respondToInvite(Email email, MeetingResponse response) {
    final meeting = _workday.meetingMatching(email);
    if (meeting != null) respond(meeting, response);
  }

  /// The meetings that conflict with [meeting].
  List<Meeting> overlapping(Meeting meeting) => [
    for (final other in _workday.allKnownMeetings)
      if (meetingsOverlap(meeting, other)) other,
  ];

  void resolveConflict(BuildContext context, Meeting meeting) => unawaited(
    showConflictDialog(
      context,
      meetings: [meeting, ...overlapping(meeting)],
      accountLabelFor: (meeting) =>
          tagFor(_workday.accountIdOfMeeting(meeting.id)),
      onRespond: respond,
      onDelete: (meeting) =>
          unawaited(_run((workday) => workday.deleteMeeting(meeting.id))),
    ),
  );

  void meetingAction(
    BuildContext context,
    Meeting meeting,
    MeetingAction action,
  ) => switch (action) {
    MeetingAction.resolveConflict => resolveConflict(context, meeting),
    MeetingAction.accept => respond(meeting, MeetingResponse.accepted),
    MeetingAction.tentative => respond(
      meeting,
      MeetingResponse.tentativelyAccepted,
    ),
    MeetingAction.decline => respond(meeting, MeetingResponse.declined),
    MeetingAction.copyJoinLink => _copy(meeting.joinUrl),
    MeetingAction.copyOrganizerEmail => _copy(meeting.organizerEmail),
    MeetingAction.delete => unawaited(
      _run((workday) => workday.deleteMeeting(meeting.id)),
    ),
  };

  // Mail

  void emailAction(
    BuildContext context,
    Email email,
    EmailAction action, {
    VoidCallback? onDisposed,
  }) {
    switch (action) {
      case EmailAction.reply:
        replyToEmail(context, email);
      case EmailAction.forward:
        forwardEmail(context, email);
      case EmailAction.copySenderAddress:
        _copy(email.fromAddress);
      case EmailAction.markSenderRead:
        unawaited(
          _run((workday) => workday.markAllFromSenderRead(email.fromAddress)),
        );
      case EmailAction.markSubjectRead:
        unawaited(
          _run((workday) => workday.markAllWithSubjectRead(email.subject)),
        );
      case EmailAction.markRead:
        unawaited(_run((workday) => workday.markRead(email.id)));
      case EmailAction.markUnread:
        unawaited(_run((workday) => workday.markUnread(email)));
      case EmailAction.flag || EmailAction.unflag:
        unawaited(
          _run(
            (workday) => workday.setFlagged(
              email.id,
              flagged: action == EmailAction.flag,
            ),
          ),
        );
      case EmailAction.starSender:
        unawaited(_run((workday) => workday.star(email)));
      case EmailAction.unstarSender:
        unawaited(_run((workday) => workday.unstarSenderOf(email)));
      case EmailAction.archive:
        onDisposed?.call();
        unawaited(_run((workday) => workday.archiveEmail(email)));
      case EmailAction.delete:
        onDisposed?.call();
        unawaited(_run((workday) => workday.deleteEmail(email)));
      case EmailAction.move:
        unawaited(moveEmail(context, email, onMoved: onDisposed));
      case EmailAction.cancelReminder:
        unawaited(_run((workday) => workday.cancelReminder(email.id)));
    }
  }

  Future<void> moveEmail(
    BuildContext context,
    Email email, {
    VoidCallback? onMoved,
  }) async {
    final folder = await showMoveToFolderDialog(
      context,
      loadFolders: () =>
          controller.guard((workday) => workday.mailFoldersFor(email)),
    );
    if (folder == null) return;
    onMoved?.call();
    await _run((workday) => workday.moveEmail(email, folder));
  }

  void remind(Email email, DateTime at) =>
      unawaited(_run((workday) => workday.remind(email, at)));

  Future<void> _browseEmailAction(
    BuildContext context,
    Email email,
    EmailAction action,
  ) => switch (action) {
    EmailAction.markRead || EmailAction.markUnread => controller.guard(
      (workday) => workday.setEmailReadFromBrowse(
        email.id,
        isRead: action == EmailAction.markRead,
        wasUnread: !email.isRead,
      ),
    ),
    EmailAction.flag || EmailAction.unflag => controller.guard(
      (workday) => workday.setEmailFlaggedFromBrowse(
        email.id,
        flagged: action == EmailAction.flag,
      ),
    ),
    EmailAction.archive => controller.guard(
      (workday) => workday.archiveEmail(email),
    ),
    EmailAction.delete => controller.guard(
      (workday) => workday.deleteEmail(email),
    ),
    _ => Future.sync(() => emailAction(context, email, action)),
  };

  void bulkAction(BulkAction action) {
    if (action == BulkAction.showAll || action == BulkAction.showCapped) {
      controller.settings.showAllEmails = action == BulkAction.showAll;
      return;
    }
    unawaited(
      _run(
        (workday) => switch (action) {
          BulkAction.markAllRead => workday.markAllVisibleRead(),
          BulkAction.markOtherRead => workday.markOtherInboxRead(),
          BulkAction.markMeetingNoticesRead => workday.markMeetingNoticesRead(),
          BulkAction.markMailingListsRead => workday.markMailingListsRead(),
          BulkAction.markExternalRead => workday.markExternalSendersRead(),
          BulkAction.flagAll => workday.setFlaggedAllVisible(flagged: true),
          BulkAction.unflagAll => workday.setFlaggedAllVisible(flagged: false),
          BulkAction.markTodayUnread => workday.markTodayUnread(),
          BulkAction.markFlaggedUnread => workday.markFlaggedUnread(),
          BulkAction.showAll || BulkAction.showCapped => Future.value(),
        },
      ),
    );
  }

  void markTodaysChatsUnread() =>
      unawaited(_run((workday) => workday.markTodayChatsUnread()));

  void markTodaysEmailsUnread() =>
      unawaited(_run((workday) => workday.markTodayUnread()));

  /// Fetches the body for the preview, and marks the message read once the
  /// body is there, so a failed load leaves it unread. The read goes to the
  /// account that held the message when it opened, whatever is viewed by
  /// then.
  Future<EmailContent> loadEmail(Email email) async {
    final owner = controller.ownerOfEmail(email.id);
    final content = await controller.guard(
      (workday) => workday.fetchEmailContent(email.id),
      byUser: false,
    );
    if (!email.isRead) {
      unawaited(
        controller.runInbox(
          owner,
          (inbox) => inbox.markRead(email.id),
          byUser: false,
        ),
      );
    }
    return content;
  }

  Future<void> openAttachment(Email email, Attachment attachment) async {
    final bytes = await _attachmentBytes(email, attachment);
    final directory = await (await getTemporaryDirectory()).createTemp(
      'blick-',
    );
    final file = File('${directory.path}/${_fileName(attachment)}');
    await file.writeAsBytes(bytes, flush: true);
    if (Platform.isAndroid) return const PhoneFiles().open(file.path);
    if (!await launchUrl(Uri.file(file.path))) {
      throw StateError('no application opens ${file.path}');
    }
  }

  Future<void> saveAttachment(Email email, Attachment attachment) async {
    if (Platform.isAndroid) {
      final bytes = await _attachmentBytes(email, attachment);
      return const PhoneFiles().save(_fileName(attachment), bytes);
    }
    final location = await getSaveLocation(
      suggestedName: _fileName(attachment),
    );
    if (location == null) return;
    final bytes = await _attachmentBytes(email, attachment);
    await File(location.path).writeAsBytes(bytes, flush: true);
  }

  Future<List<int>> _attachmentBytes(Email email, Attachment attachment) {
    final sourceId = attachment.sourceId;
    if (sourceId == null) throw StateError('attachment has no source');
    return controller.guard(
      (workday) => workday.downloadAttachment(email.id, sourceId),
    );
  }

  String _fileName(Attachment attachment) {
    final name = (attachment.filename ?? '').replaceAll(
      RegExp(r'[/\\\x00]'),
      '_',
    );
    return name.trim().isEmpty ? 'attachment' : name;
  }

  // Chats

  void chatAction(BuildContext context, ChatMessage chat, ChatAction action) {
    switch (action) {
      case ChatAction.reply:
        replyToChat(context, chat);
      case ChatAction.markRead:
        unawaited(_run((workday) => workday.markChatRead(chat)));
      case ChatAction.markUnread:
        unawaited(_run((workday) => workday.markChatUnread(chat)));
      case ChatAction.openInTeams:
        openInTeams(chat);
      case ChatAction.copyLink:
        _copy(chat.webUrl);
    }
  }

  Future<void> _browseChatAction(
    BuildContext context,
    ChatMessage chat,
    ChatAction action,
  ) => switch (action) {
    ChatAction.markRead || ChatAction.markUnread => controller.guard(
      (workday) => workday.setChatReadFromBrowse(
        chat,
        isRead: action == ChatAction.markRead,
      ),
    ),
    _ => Future.sync(() => chatAction(context, chat, action)),
  };

  /// Fetches the chat's thread for the preview, and marks the chat read, on
  /// the account that holds it now, once the frame that opened the preview is
  /// built.
  Future<ChatThread> loadChat(ChatMessage chat) {
    final chatId = chat.chatId;
    if (chatId == null) throw StateError('chat has no id');
    if (!chat.isRead) {
      final owner = controller.ownerOfChat(chat);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(
          controller.runInbox(
            owner,
            (inbox) => inbox.markChatRead(chat),
            byUser: false,
          ),
        ),
      );
    }
    return controller.guard(
      (workday) => workday.fetchChatThread(chatId),
      byUser: false,
    );
  }

  void openInTeams(ChatMessage chat) {
    _openText(chat.webUrl);
  }

  // Shared

  static const _openableSchemes = {'https', 'http', 'mailto'};

  /// Opens a web or mail link in the desktop's handler. A link in a message
  /// can name any scheme behind its visible text, so others are refused.
  void openLink(Uri url) {
    if (!_openableSchemes.contains(url.scheme.toLowerCase())) {
      _showNote(controller.l10n.linkNotOpened);
      return;
    }
    unawaited(
      launchUrl(url, mode: LaunchMode.externalApplication).then((opened) {
        if (!opened) _showNote(controller.l10n.actionFailed);
      }, onError: (Object _) => _showNote(controller.l10n.actionFailed)),
    );
  }

  void _openText(String? url) {
    if (url == null) return;
    final uri = Uri.tryParse(url);
    if (uri == null) {
      _showNote(controller.l10n.linkNotOpened);
    } else {
      openLink(uri);
    }
  }

  void _showNote(String text) =>
      controller.workday?.showTransientMessage(text, TransientKind.error);

  void _copy(String? text) {
    if (text == null || text.isEmpty) return;
    unawaited(Clipboard.setData(ClipboardData(text: text)));
  }
}

/// A screen that holds its own choice of sender and is drawn again when the
/// people to suggest arrive.
class _ComposeScreen extends StatelessWidget {
  const _ComposeScreen({required this.controller, required this.builder});

  final AppController controller;
  final StatefulWidgetBuilder builder;

  @override
  Widget build(BuildContext context) => StatefulBuilder(
    builder: (context, setState) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => builder(context, setState),
    ),
  );
}

class _AgendaScreen extends StatefulWidget {
  const _AgendaScreen({required this.actions});

  final SummaryActions actions;

  @override
  State<_AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<_AgendaScreen> {
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await widget.actions.controller.guard(
        (workday) => workday.refreshAgenda(),
      );
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    final controller = actions.controller;
    final workday = controller.workday!;
    final meetings = workday.agendaMeetings;
    return AgendaView(
      meetings: meetings,
      now: controller.clock.value,
      solarClock: controller.solarClock,
      accountLabelFor: (meeting) =>
          actions.tagFor(workday.accountIdOfMeeting(meeting.id)),
      isLoading: _loading,
      failed: _failed,
      conflictIds: {
        for (final meeting in meetings)
          if (meeting.hasConflict) meeting.id,
      },
      onRespond: actions.respond,
      onResolveConflict: (meeting) => actions.resolveConflict(context, meeting),
      onMeetingAction: (meeting, action) =>
          actions.meetingAction(context, meeting, action),
      onOpenMeeting: actions.join,
      onNewMeeting: () => actions.openNewMeeting(context),
      onClose: () => Navigator.of(context).pop(),
    );
  }
}
