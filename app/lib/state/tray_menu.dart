// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';

import '../l10n/app_localizations.dart';
import '../platform/tray.dart';
import '../ui/format.dart';
import 'account_presence.dart';

class TrayActions {
  const TrayActions({
    required this.onJoin,
    required this.onPresence,
    required this.onOutOfOffice,
    required this.onRefresh,
    required this.onShow,
    required this.onQuit,
  });

  final void Function(Uri joinUrl) onJoin;

  /// [Presence.unknown] means back to automatic.
  final void Function(Presence presence) onPresence;
  final void Function() onOutOfOffice;
  final void Function() onRefresh;
  final void Function() onShow;
  final void Function() onQuit;
}

String trayTooltip(AppLocalizations l10n, Iterable<Inbox> inboxes) =>
    l10n.trayTooltip(
      inboxes.fold(
        0,
        (sum, inbox) => sum + inbox.unreadEmailCount + inbox.unreadChatCount,
      ),
    );

/// The presence submenu reads the [viewed] inbox, or the first of [inboxes]
/// while the viewed account is signed out; with [mixed] presences it reads
/// Mixed and lists each account's.
List<TrayMenuItem> trayMenu(
  AppLocalizations l10n, {
  required Iterable<Inbox> inboxes,
  required Inbox? viewed,
  List<AccountPresence> mixed = const [],
  required DateTime now,
  required TrayActions actions,
}) {
  final meetings = [
    for (final inbox in inboxes)
      ?(inbox.currentMeeting(now) ??
          inbox.remainingLaterToday(now).firstOrNull),
  ]..sort((a, b) => a.start.compareTo(b.start));
  final meeting = meetings.firstOrNull;
  final joinUrl = switch (meeting?.joinUrl) {
    final url? => Uri.tryParse(url),
    null => null,
  };
  final shown = viewed ?? inboxes.firstOrNull;
  final presence = shown?.currentPresence ?? Presence.unknown;
  final outOfOffice = shown?.isOutOfOffice ?? false;
  return [
    if (meeting != null)
      TrayMenuItem(
        label: '${formatTimeOfDay(meeting.start)} ${meeting.subject}',
        enabled: joinUrl != null,
        onTap: joinUrl == null ? null : () => actions.onJoin(joinUrl),
      )
    else
      TrayMenuItem(label: l10n.trayNoMeetings, enabled: false),
    TrayMenuItem(
      label: l10n.trayUnreadSummary(
        inboxes.fold(0, (sum, inbox) => sum + inbox.unreadEmailCount),
        inboxes.fold(0, (sum, inbox) => sum + inbox.unreadChatCount),
      ),
      enabled: false,
    ),
    const TrayMenuItem.separator(),
    TrayMenuItem(
      label: l10n.trayPresence,
      enabled: shown != null,
      children: [
        if (mixed.isNotEmpty) ...[
          TrayMenuItem(label: l10n.presenceMixed, enabled: false),
          for (final account in mixed)
            TrayMenuItem(
              label: l10n.presenceForAccount(
                account.label,
                presenceStateLabel(
                  l10n,
                  account.presence,
                  isOutOfOffice: account.isOutOfOffice,
                ),
              ),
              enabled: false,
            ),
          const TrayMenuItem.separator(),
        ],
        for (final state in Presence.settableStates)
          TrayMenuItem(
            label: presenceLabel(l10n, state),
            checked: mixed.isEmpty && !outOfOffice && presence == state,
            onTap: () => actions.onPresence(state),
          ),
        TrayMenuItem(
          label: l10n.outOfOffice,
          checked: mixed.isEmpty && outOfOffice,
          onTap: actions.onOutOfOffice,
        ),
        const TrayMenuItem.separator(),
        TrayMenuItem(
          label: l10n.resetToAuto,
          onTap: () => actions.onPresence(Presence.unknown),
        ),
      ],
    ),
    const TrayMenuItem.separator(),
    TrayMenuItem(
      label: l10n.refresh,
      enabled: inboxes.isNotEmpty,
      onTap: actions.onRefresh,
    ),
    TrayMenuItem(label: l10n.trayShow, onTap: actions.onShow),
    TrayMenuItem(label: l10n.trayQuit, onTap: actions.onQuit),
  ];
}
