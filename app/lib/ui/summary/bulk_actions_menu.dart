// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'menu_support.dart';
import 'summary_theme.dart';

enum BulkAction {
  markAllRead,
  markOtherRead,
  markMeetingNoticesRead,
  markMailingListsRead,
  markExternalRead,
  flagAll,
  unflagAll,
  showAll,
  showCapped,
  markTodayUnread,
  markFlaggedUnread,
}

/// The ellipsis menu of the email section header. Counts and which entries
/// appear come from [emails], the rows currently visible.
class BulkActionsMenu extends StatelessWidget {
  const BulkActionsMenu({
    super.key,
    required this.emails,
    required this.totalUnread,
    required this.isShowingAll,
    required this.isExternalSender,
    required this.isBusy,
    required this.onSelected,
  });

  final List<Email> emails;
  final int totalUnread;
  final bool isShowingAll;

  final bool Function(Email email) isExternalSender;
  final bool isBusy;
  final ValueChanged<BulkAction> onSelected;

  List<MenuEntry<BulkAction>> _entries(AppLocalizations l10n) {
    final flaggedCount = emails.where((email) => email.isFlagged).length;
    final unflaggedCount = emails.length - flaggedCount;
    final otherCount = emails
        .where((email) => email.inferenceClassification == 'other')
        .length;
    final meetingNoticeCount = emails
        .where((email) => email.isMeetingNotice)
        .length;
    final mailingListCount = emails
        .where((email) => email.isMailingList)
        .length;
    final externalCount = emails.where(isExternalSender).length;
    final canExpand = !isShowingAll && totalUnread > emails.length;

    MenuEntry<BulkAction> item(
      BulkAction action,
      String label,
      IconData icon,
    ) => MenuAction(value: action, label: label, icon: icon);

    return tidyMenu([
      if (emails.isNotEmpty)
        item(
          BulkAction.markAllRead,
          l10n.bulkMarkReadVisible(emails.length),
          Icons.drafts_outlined,
        ),
      if (otherCount > 0)
        item(
          BulkAction.markOtherRead,
          l10n.bulkMarkReadOther(otherCount),
          Icons.layers_outlined,
        ),
      if (meetingNoticeCount > 0)
        item(
          BulkAction.markMeetingNoticesRead,
          l10n.bulkMarkReadMeetingNotices(meetingNoticeCount),
          Icons.event_available_outlined,
        ),
      if (mailingListCount > 0)
        item(
          BulkAction.markMailingListsRead,
          l10n.bulkMarkReadMailingLists(mailingListCount),
          Icons.newspaper,
        ),
      if (externalCount > 0)
        item(
          BulkAction.markExternalRead,
          l10n.bulkMarkReadExternal(externalCount),
          Icons.public,
        ),
      if (unflaggedCount > 0)
        item(
          BulkAction.flagAll,
          l10n.bulkFlag(unflaggedCount),
          Icons.flag_outlined,
        ),
      if (flaggedCount > 0)
        item(BulkAction.unflagAll, l10n.bulkUnflag(flaggedCount), Icons.flag),
      const MenuSeparator(),
      if (canExpand)
        item(BulkAction.showAll, l10n.bulkShowAll(totalUnread), Icons.list)
      else if (isShowingAll)
        item(BulkAction.showCapped, l10n.bulkShowTop, Icons.list),
      const MenuSeparator(),
      item(
        BulkAction.markTodayUnread,
        l10n.bulkMarkUnreadToday,
        Icons.mark_email_unread_outlined,
      ),
      item(
        BulkAction.markFlaggedUnread,
        l10n.bulkMarkUnreadFlagged,
        Icons.flag_circle_outlined,
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuTrigger<BulkAction>(
      tooltip: l10n.bulkActions,
      entries: _entries(l10n),
      onSelected: onSelected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: isBusy
            ? SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.accentColor,
                ),
              )
            : Icon(Icons.more_horiz, size: 18, color: context.accentColor),
      ),
    );
  }
}
