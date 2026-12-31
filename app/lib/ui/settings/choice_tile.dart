// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

/// A settings row that picks one of [choices] from a menu.
class ChoiceTile<T extends Object> extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.title,
    required this.value,
    required this.choices,
    required this.label,
    required this.onChanged,
  });

  final String title;
  final T value;
  final List<T> choices;
  final String Function(T choice) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    trailing: DropdownButton<T>(
      value: value,
      underline: const SizedBox.shrink(),
      onChanged: (choice) {
        if (choice != null) onChanged(choice);
      },
      items: [
        for (final choice in choices)
          DropdownMenuItem(value: choice, child: Text(label(choice))),
      ],
    ),
  );
}
