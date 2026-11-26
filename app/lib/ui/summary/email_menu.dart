// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'menu_support.dart';

enum EmailAction {
  reply,
  forward,
  copySenderAddress,
  markSenderRead,
  markSubjectRead,
  markRead,
  markUnread,
  flag,
  unflag,
  starSender,
  unstarSender,
  archive,
  move,
  delete,
  cancelReminder,
}

Set<EmailAction> emailActionsFor(
  Email email, {
  required bool isStarred,
  required bool hasReminder,
  int senderUnreadCount = 1,
  int subjectUnreadCount = 1,
}) => {
  EmailAction.reply,
  EmailAction.forward,
  if (email.fromAddress.isNotEmpty) EmailAction.copySenderAddress,
  if (email.fromAddress.isNotEmpty && senderUnreadCount > 1)
    EmailAction.markSenderRead,
  if (subjectUnreadCount > 1) EmailAction.markSubjectRead,
  if (email.isRead) EmailAction.markUnread else EmailAction.markRead,
  if (email.isFlagged) EmailAction.unflag else EmailAction.flag,
  if (email.fromAddress.isNotEmpty)
    if (isStarred) EmailAction.unstarSender else EmailAction.starSender,
  EmailAction.archive,
  EmailAction.move,
  EmailAction.delete,
  if (hasReminder) EmailAction.cancelReminder,
};

/// Archive, Move and Delete.
const filingActions = {
  EmailAction.archive,
  EmailAction.move,
  EmailAction.delete,
};

List<MenuEntry<EmailAction>> emailMenuEntries(
  AppLocalizations l10n,
  Set<EmailAction> actions, {
  int senderUnreadCount = 1,
  int subjectUnreadCount = 1,
}) {
  MenuEntry<EmailAction>? item(
    EmailAction action,
    String label,
    IconData icon, {
    bool destructive = false,
  }) => actions.contains(action)
      ? MenuAction(
          value: action,
          label: label,
          icon: icon,
          destructive: destructive,
        )
      : null;

  return tidyMenu([
    ?item(EmailAction.reply, l10n.emailReply, Icons.reply),
    ?item(EmailAction.forward, l10n.emailForward, Icons.forward),
    const MenuSeparator(),
    ?item(EmailAction.markRead, l10n.emailMarkRead, Icons.drafts_outlined),
    ?item(
      EmailAction.markUnread,
      l10n.emailMarkUnread,
      Icons.mark_email_unread_outlined,
    ),
    ?item(EmailAction.flag, l10n.emailFlag, Icons.flag_outlined),
    ?item(EmailAction.unflag, l10n.emailUnflag, Icons.flag),
    ?item(EmailAction.starSender, l10n.emailStarSender, Icons.star_outline),
    ?item(EmailAction.unstarSender, l10n.emailUnstarSender, Icons.star),
    ?item(
      EmailAction.markSenderRead,
      l10n.emailMarkReadFromSender(senderUnreadCount),
      Icons.person_outline,
    ),
    ?item(
      EmailAction.markSubjectRead,
      l10n.emailMarkReadWithSubject(subjectUnreadCount),
      Icons.subject,
    ),
    ?item(
      EmailAction.copySenderAddress,
      l10n.emailCopySenderAddress,
      Icons.copy,
    ),
    const MenuSeparator(),
    ?item(EmailAction.archive, l10n.emailArchive, Icons.archive_outlined),
    ?item(EmailAction.move, l10n.emailMoveTo, Icons.folder_outlined),
    ?item(
      EmailAction.delete,
      l10n.emailDelete,
      Icons.delete_outline,
      destructive: true,
    ),
  ]);
}

class EmailMenuButton extends StatelessWidget {
  const EmailMenuButton({
    super.key,
    required this.actions,
    required this.onSelected,
    this.senderUnreadCount = 1,
    this.subjectUnreadCount = 1,
  });

  final int senderUnreadCount;
  final int subjectUnreadCount;
  final Set<EmailAction> actions;
  final ValueChanged<EmailAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MoreMenuButton<EmailAction>(
      tooltip: l10n.moreActions,
      entries: emailMenuEntries(
        l10n,
        actions,
        senderUnreadCount: senderUnreadCount,
        subjectUnreadCount: subjectUnreadCount,
      ),
      onSelected: onSelected,
    );
  }
}
