// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../accounts/account_tag.dart';
import '../lists/browse_list_support.dart';
import '../summary/summary_theme.dart';

/// The starred senders with a remove button each, and a form to add one by
/// name and address.
class StarredSendersView extends StatefulWidget {
  const StarredSendersView({
    super.key,
    required this.senders,
    required this.onAdd,
    required this.onRemove,
    required this.onBack,
    this.tags = const {},
  });

  final List<StarredSender> senders;

  /// The tags of the accounts that star each address, while viewing all
  /// accounts.
  final Map<String, List<String>> tags;
  final ValueChanged<StarredSender> onAdd;
  final ValueChanged<String> onRemove;
  final VoidCallback onBack;

  @override
  State<StarredSendersView> createState() => _StarredSendersViewState();
}

class _StarredSendersViewState extends State<StarredSendersView> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  bool _addressInvalid = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  void _add() {
    final address = EmailAddressValidation.normalized(_address.text);
    if (address == null) {
      setState(() => _addressInvalid = true);
      return;
    }
    widget.onAdd(StarredSender(displayName: _name.text, address: address));
    setState(() => _addressInvalid = false);
    _name.clear();
    _address.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BrowseScaffold(
      title: l10n.starredSenders,
      onClose: widget.onBack,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: InputDecoration(labelText: l10n.senderName),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _address,
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    labelText: l10n.senderAddress,
                    errorText: _addressInvalid ? l10n.invalidAddress : null,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(onPressed: _add, child: Text(l10n.add)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (widget.senders.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                l10n.noStarredSenders,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.mutedColor),
              ),
            )
          else
            for (final sender in widget.senders)
              ListTile(
                title: Row(
                  children: [
                    Flexible(child: Text(sender.displayName)),
                    for (final label in widget.tags[sender.address] ?? const [])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: AccountTag(label: label),
                      ),
                  ],
                ),
                subtitle: sender.displayName == sender.address
                    ? null
                    : Text(sender.address),
                trailing: IconButton(
                  tooltip: l10n.unstarSenderNamed(sender.displayName),
                  icon: const Icon(Icons.star_border),
                  onPressed: () => widget.onRemove(sender.address),
                ),
              ),
        ],
      ),
    );
  }
}
