// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import 'summary_theme.dart';

sealed class MenuEntry<T> {
  const MenuEntry();
}

final class MenuAction<T> extends MenuEntry<T> {
  const MenuAction({
    required this.value,
    required this.label,
    required this.icon,
    this.destructive = false,
    this.checked = false,
    this.iconColor,
  });

  final T value;
  final String label;
  final IconData icon;
  final bool destructive;
  final bool checked;
  final Color? iconColor;
}

/// A line of information in a menu, not a choice.
final class MenuNote<T> extends MenuEntry<T> {
  const MenuNote({required this.label, this.icon, this.iconColor});

  final String label;
  final IconData? icon;
  final Color? iconColor;
}

final class MenuSeparator<T> extends MenuEntry<T> {
  const MenuSeparator();
}

/// Drops separators that would lead, trail or double up after entries were
/// filtered out.
List<MenuEntry<T>> tidyMenu<T>(List<MenuEntry<T>> entries) {
  final tidy = <MenuEntry<T>>[];
  for (final entry in entries) {
    if (entry is MenuSeparator<T> &&
        (tidy.isEmpty || tidy.last is MenuSeparator<T>)) {
      continue;
    }
    tidy.add(entry);
  }
  if (tidy.isNotEmpty && tidy.last is MenuSeparator<T>) tidy.removeLast();
  return tidy;
}

List<PopupMenuEntry<T>> _popupEntries<T>(
  BuildContext context,
  List<MenuEntry<T>> entries,
) {
  final destructive = Theme.of(context).colorScheme.error;
  return [
    for (final entry in tidyMenu(entries))
      switch (entry) {
        MenuSeparator<T>() => const PopupMenuDivider(),
        MenuNote<T>(:final label, :final icon, :final iconColor) =>
          PopupMenuItem<T>(
            enabled: false,
            height: 32,
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: iconColor ?? context.mutedColor),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Text(label)),
              ],
            ),
          ),
        MenuAction<T>() => PopupMenuItem<T>(
          value: entry.value,
          height: 36,
          child: Row(
            children: [
              Icon(
                entry.icon,
                size: 18,
                color:
                    entry.iconColor ??
                    (entry.destructive ? destructive : context.mutedColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  entry.label,
                  style: entry.destructive
                      ? TextStyle(color: destructive)
                      : null,
                ),
              ),
              if (entry.checked) ...[
                const SizedBox(width: 16),
                Icon(Icons.check, size: 16, color: context.accentColor),
              ],
            ],
          ),
        ),
      },
  ];
}

/// Opens [entries] as a menu at the pointer.
class ContextMenuRegion<T> extends StatelessWidget {
  const ContextMenuRegion({
    super.key,
    required this.entries,
    required this.onSelected,
    required this.child,
  });

  final List<MenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final Widget child;

  Future<void> _open(BuildContext context, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final chosen = await showMenu<T>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(at.dx, at.dy, 0, 0),
        Offset.zero & overlay.size,
      ),
      items: _popupEntries(context, entries),
    );
    if (chosen != null) onSelected(chosen);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onSecondaryTapUp: (details) => _open(context, details.globalPosition),
    child: child,
  );
}

/// A menu opened by tapping [child], for triggers that are not an icon.
class MenuTrigger<T> extends StatelessWidget {
  const MenuTrigger({
    super.key,
    required this.entries,
    required this.onSelected,
    required this.tooltip,
    required this.child,
  });

  final List<MenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: tooltip,
    padding: EdgeInsets.zero,
    onSelected: onSelected,
    itemBuilder: (context) => _popupEntries(context, entries),
    child: child,
  );
}

/// The "more" button that carries the same menu as the right click.
class MoreMenuButton<T> extends StatelessWidget {
  const MoreMenuButton({
    super.key,
    required this.entries,
    required this.onSelected,
    required this.tooltip,
    this.icon = Icons.more_horiz,
  });

  final List<MenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: tooltip,
    icon: Icon(icon, size: 18, color: context.mutedColor),
    padding: EdgeInsets.zero,
    iconSize: 18,
    splashRadius: 16,
    style: const ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(28, 28)),
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
    ),
    onSelected: onSelected,
    itemBuilder: (context) => _popupEntries(context, entries),
  );
}
