// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

part of 'inbox.dart';

mixin _BulkActions on _InboxCore {
  List<Email> get _visibleEmails => _summary?.emails ?? const [];

  Future<void> markAllVisibleRead() => _runBulkMarkRead([..._visibleEmails]);

  /// The mail Focused Inbox classified as Other.
  Future<void> markOtherInboxRead() => _runBulkMarkRead(
    _visibleEmails.where((e) => e.inferenceClassification == 'other').toList(),
  );

  /// Cancellations and RSVP responses; the invite itself stays, since it
  /// may still need an answer.
  Future<void> markMeetingNoticesRead() =>
      _runBulkMarkRead(_visibleEmails.where((e) => e.isMeetingNotice).toList());

  Future<void> markMailingListsRead() =>
      _runBulkMarkRead(_visibleEmails.where((e) => e.isMailingList).toList());

  /// Mail from any domain other than the user's own.
  Future<void> markExternalSendersRead() =>
      _runBulkMarkRead(_visibleEmails.where(isExternalSender).toList());

  Future<void> markAllFromSenderRead(String address) async {
    if (address.isEmpty) return;
    await _runBulkMarkRead(
      _visibleEmails.where((e) => e.fromAddress == address).toList(),
    );
  }

  /// Every message of the thread [subject] belongs to, ignoring Re: and Fwd:.
  Future<void> markAllWithSubjectRead(String subject) async {
    final key = normalizedSubjectKey(subject);
    if (key.isEmpty) return;
    await _runBulkMarkRead(
      _visibleEmails
          .where((e) => normalizedSubjectKey(e.subject) == key)
          .toList(),
    );
  }

  /// Flags or unflags every visible message not already so, in one batch,
  /// reverting only those Graph refused, and offers the reverse as undo.
  Future<void> setFlaggedAllVisible({required bool flagged}) async {
    final ids = [
      for (final email in _visibleEmails)
        if (email.isFlagged != flagged) email.id,
    ];
    if (ids.isEmpty) return;
    await _batchFlipFlagged(ids, flagged: flagged);
    _setCountedUndo(
      ids.length,
      (n) => '${flagged ? 'Flagged' : 'Unflagged'} $n',
      () => _batchFlipFlagged(ids, flagged: !flagged),
    );
  }

  /// Every message read today goes back to unread, so a day cleared
  /// elsewhere shows up again. [onNothing] takes the note that there is
  /// nothing to mark in place of the banner.
  Future<void> markTodayUnread({void Function(String note)? onNothing}) =>
      _runBulkUnread(
        BulkActivity.todaysEmails,
        onNothing: onNothing,
        nothing: 'No read email from today to mark unread.',
        failure: "Couldn't mark today's email unread. Try again.",
        work: () async {
          final ids = await _graph.idsOfReadEmailsReceivedToday();
          await _resurfaceAsUnread(ids, (n) => 'Marked $n today unread');
          return ids.length;
        },
      );

  /// Every read, flagged Inbox message goes back to unread. [onNothing]
  /// takes the note that there is nothing to mark in place of the banner.
  Future<void> markFlaggedUnread({void Function(String note)? onNothing}) =>
      _runBulkUnread(
        BulkActivity.flaggedEmails,
        onNothing: onNothing,
        nothing: 'No read flagged email to mark unread.',
        failure: "Couldn't mark flagged email unread. Try again.",
        work: () async {
          final ids = await _graph.idsOfReadFlaggedEmails();
          await _resurfaceAsUnread(ids, (n) => 'Marked $n flagged unread');
          return ids.length;
        },
      );

  Future<void> _runBulkMarkRead(List<Email> emails) async {
    if (emails.isEmpty) return;
    final ids = [for (final email in emails) email.id];
    await _performMarkRead(emails);
    _setCountedUndo(
      ids.length,
      (n) => 'Marked $n read',
      () => _undoMarkRead(ids),
    );
  }

  /// Removes [emails] from the glance, marks them read in one batch, and
  /// puts back only those Graph refused. Tops the list up afterwards when
  /// the cap was hiding more unread mail.
  Future<void> _performMarkRead(List<Email> emails) async {
    final ids = [for (final email in emails) email.id];
    final idSet = ids.toSet();
    final summary = _summary;
    summary?.emails.removeWhere((e) => idSet.contains(e.id));
    if (summary != null) summary.totalUnreadEmails -= ids.length;
    _changed();
    try {
      final failed = await _graph.batchMarkRead(ids);
      _restoreToGlance(emails.where((e) => failed.contains(e.id)).toList());
      final current = _summary;
      if (current != null &&
          current.totalUnreadEmails > current.emails.length) {
        await _reloadEmails();
      }
    } catch (error, stack) {
      _restoreToGlance(emails);
      _rethrowSignIn(error, stack);
    }
  }

  /// Puts [emails] back in received order, skipping any a refresh already
  /// put back.
  void _restoreToGlance(List<Email> emails) {
    final summary = _summary;
    if (summary == null) return;
    final present = {for (final e in summary.emails) e.id};
    final missing = emails.where((e) => !present.contains(e.id)).toList();
    if (missing.isEmpty) return;
    summary.emails
      ..addAll(missing)
      ..sort((a, b) => b.received.compareTo(a.received));
    summary.totalUnreadEmails += missing.length;
    _changed();
  }

  Future<void> _undoMarkRead(List<String> ids) async {
    try {
      await _graph.batchMarkUnread(ids);
    } catch (error, stack) {
      _rethrowSignIn(error, stack);
    }
    await _reloadEmails();
  }

  /// Marks [ids] unread, refetches the glance they now belong on, and offers
  /// marking them read again as undo, summarized by [describe]. Nothing to
  /// flip, no undo.
  Future<void> _resurfaceAsUnread(
    List<String> ids,
    String Function(int count) describe,
  ) async {
    if (ids.isEmpty) return;
    await _graph.batchMarkUnread(ids);
    await _reloadEmails();
    _setCountedUndo(ids.length, describe, () async {
      try {
        await _graph.batchMarkRead(ids);
      } catch (error, stack) {
        _rethrowSignIn(error, stack);
      }
      await _reloadEmails();
    });
  }

  Future<void> _batchFlipFlagged(
    List<String> ids, {
    required bool flagged,
  }) async {
    final idSet = ids.toSet();
    _flipFlagged(idSet, flagged: flagged);
    try {
      final failed = await _graph.batchSetFlagged(ids, flagged: flagged);
      if (failed.isNotEmpty) _flipFlagged(failed, flagged: !flagged);
    } catch (error, stack) {
      _flipFlagged(idSet, flagged: !flagged);
      _rethrowSignIn(error, stack);
    }
  }

  void _flipFlagged(Set<String> ids, {required bool flagged}) {
    final emails = _summary?.emails;
    if (emails == null) return;
    for (var i = 0; i < emails.length; i++) {
      if (ids.contains(emails[i].id)) {
        emails[i] = emails[i].copyWith(isFlagged: flagged);
      }
    }
    _changed();
  }
}
