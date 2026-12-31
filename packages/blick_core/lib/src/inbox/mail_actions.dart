// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _MailActions on _InboxCore {
  /// Marks a message read. When it is on the glance it leaves at once and
  /// comes back in place if Graph refuses, unless Graph no longer has it
  /// under that id (moved or deleted meanwhile); a message from browse or
  /// search that is not on the glance is still marked.
  @override
  Future<void> markRead(String emailId) async {
    final summary = _summary;
    final index = summary?.emails.indexWhere((e) => e.id == emailId) ?? -1;
    final removed = index < 0 ? null : summary!.emails.removeAt(index);
    if (removed != null) {
      summary!.totalUnreadEmails -= 1;
      _changed();
    }
    try {
      await _graph.markEmailRead(emailId);
    } catch (error, stack) {
      final gone = error is GraphError && error.status == 404;
      if (removed != null && !gone) {
        final current = _summary;
        if (current != null && !current.emails.any((e) => e.id == emailId)) {
          _insertByDate(
            current.emails,
            removed,
            (e) => e.received.isBefore(removed.received),
          );
          current.totalUnreadEmails += 1;
          _changed();
        }
      }
      _rethrowSignIn(error, stack);
    }
  }

  /// Marks [email] unread and puts it back on the glance in received order.
  Future<void> markUnread(Email email) async {
    try {
      await _graph.markEmailUnread(email.id);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      return;
    }
    final summary = _summary;
    if (summary == null) return;
    if (!summary.emails.any((e) => e.id == email.id)) {
      _insertByDate(
        summary.emails,
        email,
        (e) => e.received.isBefore(email.received),
      );
    }
    summary.totalUnreadEmails += 1;
    _changed();
  }

  /// Sets the flag on a glance message, optimistically. The caller passes
  /// the state it wants, so quick repeats cannot oscillate.
  Future<void> setFlagged(String emailId, {required bool flagged}) async {
    final emails = _summary?.emails;
    final index = emails?.indexWhere((e) => e.id == emailId) ?? -1;
    if (emails == null || index < 0) return;
    final original = emails[index];
    emails[index] = original.copyWith(isFlagged: flagged);
    _changed();
    try {
      if (flagged) {
        await _graph.flagEmail(emailId);
      } else {
        await _graph.unflagEmail(emailId);
      }
    } catch (error, stack) {
      final current = _summary?.emails;
      final at = current?.indexWhere((e) => e.id == emailId) ?? -1;
      if (current != null && at >= 0) current[at] = original;
      _changed();
      _rethrowSignIn(error, stack);
    }
  }

  /// Files [email] into [destination] (a folder id or well-known name),
  /// optimistically, and offers an undo that moves it back. [verb] names the
  /// done action in the undo banner ("Archived"), [action] the failed one in
  /// the error note ("archive").
  Future<void> disposeEmail(
    Email email,
    String destination, {
    required String verb,
    required String action,
  }) async {
    final summary = _summary;
    final index = summary?.emails.indexWhere((e) => e.id == email.id) ?? -1;
    if (index >= 0) {
      summary!.emails.removeAt(index);
      if (!email.isRead) _adjustUnreadEmails(-1);
      _changed();
    }
    final String movedId;
    try {
      movedId = await _graph.moveMessage(email.id, destination);
    } catch (error, stack) {
      _restoreEmailToGlance(email);
      _rethrowSignIn(error, stack);
      showTransientMessage(
        "Couldn't $action that message.",
        TransientKind.error,
      );
      return;
    }
    await _followReminder(email, movedId);
    _setPendingUndo(
      UndoableBulkAction(
        summary: '$verb "${truncate(email.subject, maxLength: 30)}"',
        undo: () => _undoDispose(email, movedId),
      ),
    );
  }

  Future<void> archiveEmail(Email email) => disposeEmail(
    email,
    WellKnownFolder.archive,
    verb: 'Archived',
    action: 'archive',
  );

  Future<void> deleteEmail(Email email) => disposeEmail(
    email,
    WellKnownFolder.deletedItems,
    verb: 'Deleted',
    action: 'delete',
  );

  Future<void> moveEmail(Email email, MailFolder folder) =>
      disposeEmail(email, folder.id, verb: 'Moved', action: 'move');

  /// Moves a filed message back to the Inbox. Graph re-creates it on each
  /// move, so the restored row carries the id this move returns.
  Future<void> _undoDispose(Email email, String movedId) async {
    final String restoredId;
    try {
      restoredId = await _graph.moveMessage(movedId, WellKnownFolder.inbox);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
      showTransientMessage("Couldn't undo that.", TransientKind.error);
      return;
    }
    await _followReminder(email.copyWith(id: movedId), restoredId);
    _restoreEmailToGlance(email.copyWith(id: restoredId));
  }

  void _restoreEmailToGlance(Email email) {
    final summary = _summary;
    if (summary == null || summary.emails.any((e) => e.id == email.id)) {
      return;
    }
    _insertByDate(
      summary.emails,
      email,
      (e) => e.received.isBefore(email.received),
    );
    if (!email.isRead) _adjustUnreadEmails(1);
    _changed();
  }

  void _adjustUnreadEmails(int delta) {
    final summary = _summary;
    if (summary == null) return;
    final next = summary.totalUnreadEmails + delta;
    summary.totalUnreadEmails = next < 0 ? 0 : next;
  }

  /// The folders the Move picker offers.
  Future<List<MailFolder>> mailFoldersFor(Email email) =>
      _graph.fetchMailFolders();

  /// True when the sender's domain differs from the mailbox's own; false
  /// while the mailbox's domain is unknown.
  @override
  bool isExternalSender(Email email) {
    final domain = _graph.userMailDomain;
    final at = email.fromAddress.indexOf('@');
    if (domain.isEmpty || at < 0) return false;
    return email.fromAddress.substring(at + 1).toLowerCase() != domain;
  }

  Future<EmailContent> fetchEmailContent(String emailId) =>
      _graph.fetchEmailContent(emailId);

  /// One attachment's bytes; [attachmentId] is the resolved attachment's
  /// `sourceId`.
  Future<Uint8List> downloadAttachment(String emailId, String attachmentId) =>
      _graph.downloadAttachment(emailId, attachmentId);

  /// The message's new text as plain text, else its quoted history, else a
  /// placeholder.
  Future<String> emailPlainText(String emailId) async {
    final content = await _graph.fetchEmailContent(emailId);
    final parsed = content.parsed(
      options: const KlartextOptions(separateSignature: false),
    );
    final visible = parsed.visible.trim();
    if (visible.isNotEmpty) return visible;
    final quoted = parsed.quoted?.trim() ?? '';
    return quoted.isEmpty ? '(no message body)' : quoted;
  }

  // Starred senders

  /// Chat messages carry only the sender's display name, so chats match on
  /// that.
  bool isStarredName(String displayName) =>
      _starredStore.isNameStarred(displayName);

  bool isStarred(Email email) =>
      email.fromAddress.isNotEmpty &&
      _starredAddresses.contains(StarredSender.normalize(email.fromAddress));

  Future<void> star(Email email) =>
      starSender(displayName: email.from, address: email.fromAddress);

  Future<void> starSender({
    required String displayName,
    required String address,
  }) async {
    await _starredStore.star(
      StarredSender(displayName: displayName, address: address),
    );
    _reloadStarredSenders();
    _changed();
  }

  Future<void> unstar(String address) async {
    await _starredStore.unstar(address);
    _reloadStarredSenders();
    _changed();
  }

  Future<void> unstarSenderOf(Email email) => unstar(email.fromAddress);

  // Email reminders

  /// Schedules a reminder of [email] at [date], replacing any earlier one.
  Future<void> remind(Email email, DateTime date) async {
    final reminder = _emailReminder(email, date);
    if (!await _notify(() => _notifier.schedule(reminder))) {
      showTransientMessage("Couldn't set a reminder.", TransientKind.error);
      return;
    }
    _reminders[email.id] = reminder;
    await _saveReminders();
    _changed();
    showTransientMessage(
      'Reminder set: ${formatMeetingTime(date, now: _now())}.',
      TransientKind.info,
    );
  }

  Future<void> cancelReminder(String emailId) async {
    final reminder = _reminders.remove(emailId);
    if (reminder == null) return;
    await _notify(() => _notifier.cancel(reminder.id));
    await _saveReminders();
    _changed();
  }

  /// Drops reminders that have fired and hands the pending ones to the
  /// notifier again, which also restores them after a restart.
  Future<void> reloadReminders() async {
    final now = _now();
    final before = _reminders.length;
    _reminders.removeWhere((_, reminder) => !reminder.fireAt!.isAfter(now));
    for (final reminder in _reminders.values) {
      await _notify(() => _notifier.schedule(reminder));
    }
    if (_reminders.length != before) {
      await _saveReminders();
      _changed();
    }
  }

  /// Moves a reminder to the id a moved message now has.
  Future<void> _followReminder(Email email, String newId) async {
    final reminder = _reminders.remove(email.id);
    if (reminder == null) return;
    await _notify(() => _notifier.cancel(reminder.id));
    final moved = _emailReminder(email.copyWith(id: newId), reminder.fireAt!);
    if (await _notify(() => _notifier.schedule(moved))) {
      _reminders[newId] = moved;
    } else {
      showTransientMessage("Couldn't set a reminder.", TransientKind.error);
    }
    await _saveReminders();
    _changed();
  }

  Future<void> _saveReminders() => _reminders.isEmpty
      ? _store.remove(_InboxCore._remindersKey)
      : _store.setString(
          _InboxCore._remindersKey,
          jsonEncode({
            for (final MapEntry(key: id, value: reminder) in _reminders.entries)
              id: _reminderToJson(reminder),
          }),
        );

  // Browse and search: these always reach Graph and keep the glance
  // consistent without adding strangers to it. They throw so the browse row
  // can revert itself.

  /// Full-text search of the whole mailbox; the caller owns the results.
  Future<List<Email>> searchEmails(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    return _graph.searchEmails(trimmed);
  }

  /// The recent Inbox, read and unread, newest first, one page of
  /// [Inbox.recentPageSize] received before [before].
  Future<List<Email>> recentInbox({DateTime? before}) =>
      _graph.recentInbox(before: before, top: Inbox.recentPageSize);

  /// [wasUnread] says whether the row was unread, even when it is not on
  /// the glance, so the unread total stays honest.
  Future<void> setEmailReadFromBrowse(
    String emailId, {
    required bool isRead,
    required bool wasUnread,
  }) async {
    if (!isRead) {
      await _graph.markEmailUnread(emailId);
      return;
    }
    await _graph.markEmailRead(emailId);
    _summary?.emails.removeWhere((e) => e.id == emailId);
    if (wasUnread) _adjustUnreadEmails(-1);
    _changed();
  }

  Future<void> setEmailFlaggedFromBrowse(
    String emailId, {
    required bool flagged,
  }) async {
    if (flagged) {
      await _graph.flagEmail(emailId);
    } else {
      await _graph.unflagEmail(emailId);
    }
    final emails = _summary?.emails;
    final index = emails?.indexWhere((e) => e.id == emailId) ?? -1;
    if (emails == null || index < 0) return;
    emails[index] = emails[index].copyWith(isFlagged: flagged);
    _changed();
  }

  // Compose and send

  /// Reads who the user writes to and chats with, for
  /// [recipientSuggestions], unless it did within [Inbox.contactsLifetime].
  /// A read that fails leaves its part out and is tried again next time.
  Future<void> loadContacts() async {
    final loaded = _contactsLoadedAt;
    if (loaded != null && _now().difference(loaded) < Inbox.contactsLifetime) {
      return;
    }
    var failed = false;
    Future<List<AddressBookEntry>> attempt(
      Future<List<AddressBookEntry>> read,
    ) async {
      try {
        return await read;
      } catch (error, stack) {
        _rethrowSignIn(error, stack);
        failed = true;
        return const [];
      }
    }

    final [sent, chats] = await Future.wait([
      attempt(_graph.sentRecipients()),
      attempt(_graph.chatPartners()),
    ]);
    if (_finished) return;
    if (failed && sent.isEmpty && chats.isEmpty) return;
    _contacts = RecipientSuggest.ranked([...sent, ...chats]);
    _contactsLoadedAt = failed ? null : _now();
    _changed();
  }

  /// People to complete a typed recipient from: those [loadContacts] read,
  /// then everyone in the fetched mail (senders, To and Cc). Unique by
  /// address, without the user or invalid addresses.
  List<AddressBookEntry> recipientSuggestions() {
    final me = _graph.currentUserMail.toLowerCase();
    final seen = <String>{};
    final entries = <AddressBookEntry>[];
    void add(String name, String address) {
      if (!EmailAddressValidation.isValid(address)) return;
      final key = address.toLowerCase();
      if (key == me || !seen.add(key)) return;
      entries.add(
        AddressBookEntry(name: name.isEmpty ? address : name, address: address),
      );
    }

    for (final contact in _contacts) {
      add(contact.name, contact.address);
    }
    for (final email in _summary?.emails ?? const <Email>[]) {
      add(email.from, email.fromAddress);
      for (final recipient in [...email.toRecipients, ...email.ccRecipients]) {
        add(recipient.name, recipient.address);
      }
    }
    return entries;
  }

  /// Replies to all. Replying counts as handling the message, so it leaves
  /// the glance and is marked read.
  Future<void> replyAllToEmail(
    String emailId,
    String comment, {
    List<OutgoingAttachment> attachments = const [],
  }) async {
    await _graph.replyAllToEmail(emailId, comment, attachments: attachments);
    final emails = _summary?.emails;
    final index = emails?.indexWhere((e) => e.id == emailId) ?? -1;
    if (emails != null && index >= 0) {
      emails.removeAt(index);
      _adjustUnreadEmails(-1);
      _changed();
    }
    unawaited(_graph.markEmailRead(emailId).catchError((Object _) {}));
  }

  /// Sends a new message; the addresses arrive validated.
  Future<void> sendNewEmail({
    required String subject,
    required String body,
    required List<String> to,
    required List<String> cc,
    required List<String> bcc,
    List<OutgoingAttachment> attachments = const [],
  }) => _graph.sendMail(
    subject: subject,
    body: body,
    to: to,
    cc: cc,
    bcc: bcc,
    attachments: attachments,
  );

  /// Forwards; forwarding is not handling, so the row stays unread.
  Future<void> forwardEmail(
    String emailId,
    String comment,
    List<String> to, {
    List<OutgoingAttachment> attachments = const [],
  }) => _graph.forwardEmail(emailId, comment, to, attachments: attachments);
}

LocalNotification _emailReminder(Email email, DateTime date) =>
    LocalNotification(
      id: 'blick.reminder.${email.id}',
      title: email.from,
      subtitle: email.subject,
      body: email.preview,
      group: 'blick.reminder',
      fireAt: date,
      payload: _emailPayload(email),
    );

Map<String, String> _emailPayload(Email email) => {
  'emailId': email.id,
  'emailSubject': email.subject,
  'emailFrom': email.from,
  'emailFromAddress': email.fromAddress,
  'emailPreview': email.preview,
  'emailReceived': email.received.toUtc().toIso8601String(),
};
