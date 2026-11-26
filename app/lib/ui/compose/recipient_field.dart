// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../summary/summary_theme.dart';

/// A labeled recipient row. Addresses are typed separated by comma or
/// semicolon; the fragment being typed is matched against [suggestions] and
/// a tap on a match completes it in [controller].
class RecipientField extends StatefulWidget {
  const RecipientField({
    super.key,
    required this.label,
    required this.controller,
    required this.suggestions,
    this.enabled = true,
    this.autofocus = false,
    this.trailing,
  });

  final String label;
  final TextEditingController controller;
  final List<AddressBookEntry> suggestions;
  final bool enabled;
  final bool autofocus;

  /// Shown after the label, for the Cc/Bcc disclosure.
  final Widget? trailing;

  @override
  State<RecipientField> createState() => _RecipientFieldState();
}

class _RecipientFieldState extends State<RecipientField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _focus.addListener(_refresh);
  }

  @override
  void didUpdateWidget(RecipientField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _focus.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  List<AddressBookEntry> get _matches {
    if (!_focus.hasFocus) return const [];
    final text = widget.controller.text;
    final chosen = EmailAddressValidation.parseList(text).valid
        .map((address) => address.toLowerCase())
        .toSet();
    return RecipientSuggest.matches(
      RecipientSuggest.activeToken(text),
      widget.suggestions,
    ).where((e) => !chosen.contains(e.address.toLowerCase())).toList();
  }

  void _complete(AddressBookEntry entry) {
    final text = RecipientSuggest.completing(
      widget.controller.text,
      address: entry.address,
    );
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: context.mutedColor,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(widget.label, style: muted),
              if (widget.trailing != null) widget.trailing!,
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  autofocus: widget.autofocus,
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
              ),
            ],
          ),
        ),
        for (final entry in _matches)
          InkWell(
            onTap: () => _complete(entry),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.name),
                  if (entry.name != entry.address)
                    Text(
                      entry.address,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.mutedColor,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
