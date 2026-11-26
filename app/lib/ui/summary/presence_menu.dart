// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../format.dart';
import 'menu_support.dart';
import 'summary_theme.dart';

const _outOfOfficeColor = Color(0xFFB146C2);

enum _Special { outOfOffice }

class PresenceDot extends StatelessWidget {
  const PresenceDot({
    super.key,
    required this.presence,
    this.isOutOfOffice = false,
    this.size = 10,
  });

  final Presence presence;
  final bool isOutOfOffice;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: isOutOfOffice ? _outOfOfficeColor : Color(presence.tintArgb),
    ),
  );
}

/// The presence pill: shows the current state and opens the settable states,
/// Out of office and Reset to auto. [onSelect] gets [Presence.unknown] for
/// Reset to auto.
class PresenceMenu extends StatelessWidget {
  const PresenceMenu({
    super.key,
    required this.presence,
    required this.isOutOfOffice,
    required this.onSelect,
    required this.onSelectOutOfOffice,
  });

  final Presence presence;
  final bool isOutOfOffice;
  final ValueChanged<Presence> onSelect;
  final VoidCallback onSelectOutOfOffice;

  List<MenuEntry<Object>> _entries(AppLocalizations l10n) => [
    for (final state in Presence.settableStates)
      MenuAction<Object>(
        value: state,
        label: presenceLabel(l10n, state),
        icon: Icons.circle,
        iconColor: Color(state.tintArgb),
        checked: !isOutOfOffice && presence == state,
      ),
    MenuAction<Object>(
      value: _Special.outOfOffice,
      label: l10n.outOfOffice,
      icon: Icons.circle,
      iconColor: _outOfOfficeColor,
      checked: isOutOfOffice,
    ),
    const MenuSeparator<Object>(),
    MenuAction<Object>(
      value: Presence.unknown,
      label: l10n.resetToAuto,
      icon: Icons.restart_alt,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = isOutOfOffice
        ? l10n.outOfOffice
        : l10n.presenceTooltip(presenceLabel(l10n, presence));
    return MenuTrigger<Object>(
      entries: _entries(l10n),
      tooltip: label,
      onSelected: (choice) {
        if (choice is Presence) {
          onSelect(choice);
        } else {
          onSelectOutOfOffice();
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PresenceDot(presence: presence, isOutOfOffice: isOutOfOffice),
            Icon(Icons.expand_more, size: 16, color: context.mutedColor),
          ],
        ),
      ),
    );
  }
}
