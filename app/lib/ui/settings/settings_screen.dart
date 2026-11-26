// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/session.dart';
import '../../state/settings.dart';
import '../lists/browse_list_support.dart';
import '../registration_section.dart';
import '../summary/summary_theme.dart';
import 'bogenzeit_section.dart';
import 'starred_senders_view.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.session,
    required this.starredSenders,
    required this.onStar,
    required this.onUnstar,
    required this.onSignOut,
    required this.onClose,
    this.onQuit,
    this.workingHoursSummary,
    this.version,
  });

  final Settings settings;
  final Session session;
  final List<StarredSender> starredSenders;
  final ValueChanged<StarredSender> onStar;
  final ValueChanged<String> onUnstar;
  final VoidCallback onSignOut;
  final VoidCallback onClose;

  /// Exits the app; null hides Quit.
  final VoidCallback? onQuit;

  /// The user's Outlook working hours as text, for the working-hours footer.
  final String? workingHoursSummary;
  final String? version;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _showingStarred = false;

  Future<void> _pickBriefTime() async {
    final minutes = widget.settings.morningBriefTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (picked != null) {
      widget.settings.morningBriefTime = picked.hour * 60 + picked.minute;
    }
  }

  Future<void> _confirmSignOut() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signOutConfirmTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
    if (confirmed ?? false) widget.onSignOut();
  }

  String _nudgeLabel(AppLocalizations l10n, NudgeScope scope) =>
      switch (scope) {
        NudgeScope.off => l10n.nudgeOff,
        NudgeScope.starred => l10n.nudgeStarred,
        NudgeScope.everyone => l10n.nudgeEveryone,
      };

  Widget _nudgePicker(
    AppLocalizations l10n,
    String title,
    NudgeScope value,
    ValueChanged<NudgeScope> onChanged,
  ) => ListTile(
    title: Text(title),
    trailing: DropdownButton<NudgeScope>(
      value: value,
      underline: const SizedBox.shrink(),
      onChanged: (scope) {
        if (scope != null) onChanged(scope);
      },
      items: [
        for (final scope in NudgeScope.values)
          DropdownMenuItem(value: scope, child: Text(_nudgeLabel(l10n, scope))),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_showingStarred) {
      return StarredSendersView(
        senders: widget.starredSenders,
        onAdd: widget.onStar,
        onRemove: widget.onUnstar,
        onBack: () => setState(() => _showingStarred = false),
      );
    }
    final settings = widget.settings;
    return BrowseScaffold(
      title: l10n.settings,
      onClose: widget.onClose,
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, widget.session]),
        builder: (context, _) {
          final signedIn = widget.session.state == SessionState.signedIn;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _Section(
                    title: l10n.notifications,
                    footer: l10n.notificationsFooter,
                    children: [
                      SwitchListTile(
                        title: Text(l10n.meetingReminders),
                        value: settings.meetingReminders,
                        onChanged: (value) => settings.meetingReminders = value,
                      ),
                      _nudgePicker(
                        l10n,
                        l10n.newEmailNudge,
                        settings.newEmailNudge,
                        (scope) => settings.newEmailNudge = scope,
                      ),
                      _nudgePicker(
                        l10n,
                        l10n.newChatNudge,
                        settings.newChatNudge,
                        (scope) => settings.newChatNudge = scope,
                      ),
                    ],
                  ),
                  _Section(
                    footer: l10n.morningBriefFooter,
                    children: [
                      SwitchListTile(
                        title: Text(l10n.morningBrief),
                        value: settings.morningBrief,
                        onChanged: (value) => settings.morningBrief = value,
                      ),
                      if (settings.morningBrief) ...[
                        ListTile(
                          title: Text(l10n.morningBriefTime),
                          trailing: TextButton(
                            onPressed: _pickBriefTime,
                            child: Text(
                              TimeOfDay(
                                hour: settings.morningBriefTime ~/ 60,
                                minute: settings.morningBriefTime % 60,
                              ).format(context),
                            ),
                          ),
                        ),
                        SwitchListTile(
                          title: Text(l10n.weekdaysOnly),
                          value: settings.morningBriefWeekdaysOnly,
                          onChanged: (value) =>
                              settings.morningBriefWeekdaysOnly = value,
                        ),
                      ],
                    ],
                  ),
                  _Section(
                    footer: l10n.starredSendersFooter,
                    children: [
                      ListTile(
                        title: Text(l10n.starredSenders),
                        trailing: Text('${widget.starredSenders.length}'),
                        onTap: () => setState(() => _showingStarred = true),
                      ),
                    ],
                  ),
                  _Section(
                    footer: l10n.combinedInboxFooter,
                    children: [
                      SwitchListTile(
                        title: Text(l10n.combinedInbox),
                        value: settings.combinedInbox,
                        onChanged: (value) => settings.combinedInbox = value,
                      ),
                      SwitchListTile(
                        title: Text(l10n.showAllUnreadEmail),
                        value: settings.showAllEmails,
                        onChanged: (value) => settings.showAllEmails = value,
                      ),
                    ],
                  ),
                  if (signedIn)
                    _Section(
                      footer: [
                        if (widget.workingHoursSummary case final summary?)
                          l10n.workingHoursSummary(summary),
                        l10n.workingHoursFooter,
                      ].join(' '),
                      children: [
                        SwitchListTile(
                          title: Text(l10n.offlineOutsideWorkingHours),
                          value: settings.offlineOutsideWorkingHours,
                          onChanged: (value) =>
                              settings.offlineOutsideWorkingHours = value,
                        ),
                      ],
                    ),
                  _Section(
                    title: l10n.bogenzeit,
                    children: [BogenzeitSection(settings: settings)],
                  ),
                  _Section(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: RegistrationSection(
                          settings: settings,
                          session: widget.session,
                          onDone: widget.onClose,
                        ),
                      ),
                    ],
                  ),
                  if (signedIn)
                    _Section(
                      children: [
                        ListTile(
                          title: Center(
                            child: Text(
                              l10n.signOut,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                          onTap: _confirmSignOut,
                        ),
                      ],
                    ),
                  if (widget.onQuit case final quit?)
                    _Section(
                      children: [
                        ListTile(
                          title: Center(child: Text(l10n.quitBlick)),
                          onTap: quit,
                        ),
                      ],
                    ),
                  if (widget.version case final version?)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: Text(
                          l10n.versionLabel(version),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: context.mutedColor),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({this.title, this.footer, required this.children});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.mutedColor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title case final title?)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: context.mutedColor),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            color: context.cardColor,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
          if (footer case final footer?)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(footer, style: small),
            ),
        ],
      ),
    );
  }
}
