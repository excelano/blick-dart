// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../state/session.dart';
import '../state/settings.dart';

class RegistrationSection extends StatefulWidget {
  const RegistrationSection({
    super.key,
    required this.settings,
    required this.session,
    required this.onDone,
  });

  final Settings settings;
  final Session session;
  final VoidCallback onDone;

  @override
  State<RegistrationSection> createState() => _RegistrationSectionState();
}

class _RegistrationSectionState extends State<RegistrationSection> {
  late final _clientId = TextEditingController(
    text: widget.settings.customClientId,
  );
  late final _tenantId = TextEditingController(
    text: widget.settings.customTenantId,
  );

  @override
  void dispose() {
    _clientId.dispose();
    _tenantId.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.session.applyRegistration(_clientId.text, _tenantId.text);
    widget.onDone();
    await widget.session.signIn();
  }

  Future<void> _reset() async {
    await widget.session.resetRegistration();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final registration = widget.settings.registration;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.customRegistrationTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _clientId,
          decoration: InputDecoration(labelText: l10n.clientIdLabel),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _tenantId,
          decoration: InputDecoration(labelText: l10n.tenantIdLabel),
        ),
        const SizedBox(height: 8),
        Text(
          registration.isPublished
              ? l10n.registrationPublished
              : l10n.registrationCustom(registration.clientId),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.customRegistrationHelp,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(onPressed: _reset, child: Text(l10n.resetToDefaults)),
            FilledButton(onPressed: _save, child: Text(l10n.saveAndSignIn)),
          ],
        ),
      ],
    );
  }
}
