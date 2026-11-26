// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../format.dart';
import 'email_menu.dart';
import 'menu_support.dart';

/// The presets that apply at [now], each labeled with the time it would fire,
/// followed by Cancel reminder when one is set. Values are the
/// [ReminderPreset] or [EmailAction.cancelReminder].
List<MenuEntry<Object>> reminderMenuEntries(
  AppLocalizations l10n, {
  required DateTime now,
  required bool hasReminder,
}) => [
  for (final option in ReminderPreset.available(at: now))
    MenuAction<Object>(
      value: option.preset,
      label:
          '${reminderPresetTitle(l10n, option.preset)}  ·  '
          '${reminderTimeText(option.date)}',
      icon: Icons.notifications_none,
    ),
  if (hasReminder) ...[
    const MenuSeparator<Object>(),
    MenuAction<Object>(
      value: EmailAction.cancelReminder,
      label: l10n.cancelReminder,
      icon: Icons.notifications_off_outlined,
      destructive: true,
    ),
  ],
];

/// A bell button offering the reminder presets for an email. [reminder] is the
/// time already set, if any.
class ReminderMenuButton extends StatelessWidget {
  const ReminderMenuButton({
    super.key,
    required this.now,
    required this.reminder,
    required this.onRemind,
    required this.onCancel,
  });

  final DateTime now;
  final DateTime? reminder;
  final void Function(ReminderPreset preset, DateTime at) onRemind;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = reminder;
    return MoreMenuButton<Object>(
      icon: set == null ? Icons.notifications_none : Icons.notifications_active,
      tooltip: set == null
          ? l10n.remindMe
          : l10n.reminderAt(reminderTimeText(set)),
      entries: reminderMenuEntries(l10n, now: now, hasReminder: set != null),
      onSelected: (choice) {
        if (choice is ReminderPreset) {
          onRemind(choice, choice.date(from: now)!);
        } else {
          onCancel();
        }
      },
    );
  }
}
