// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../state/settings.dart';
import '../summary/summary_theme.dart';

/// The Bogenzeit switch and, while it is on, the latitude and longitude the
/// solar reading is computed for. A value outside its range shows an error
/// and is not saved; an empty field clears the setting.
class BogenzeitSection extends StatefulWidget {
  const BogenzeitSection({super.key, required this.settings});

  final Settings settings;

  @override
  State<BogenzeitSection> createState() => _BogenzeitSectionState();
}

class _BogenzeitSectionState extends State<BogenzeitSection> {
  late final _latitude = TextEditingController(
    text: widget.settings.bogenzeitLatitude?.toString() ?? '',
  );
  late final _longitude = TextEditingController(
    text: widget.settings.bogenzeitLongitude?.toString() ?? '',
  );
  bool _latitudeInvalid = false;
  bool _longitudeInvalid = false;

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    super.dispose();
  }

  /// Whether [text] is empty or a number within [limit] of zero, and the
  /// number to save.
  (bool, double?) _read(String text, double limit) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return (true, null);
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite || value.abs() > limit) {
      return (false, null);
    }
    return (true, value);
  }

  void _latitudeChanged(String text) {
    final (valid, value) = _read(text, 90);
    setState(() => _latitudeInvalid = !valid);
    if (valid) widget.settings.bogenzeitLatitude = value;
  }

  void _longitudeChanged(String text) {
    final (valid, value) = _read(text, 180);
    setState(() => _longitudeInvalid = !valid);
    if (valid) widget.settings.bogenzeitLongitude = value;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = widget.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: Text(l10n.useBogenzeit),
            value: settings.useBogenzeit,
            onChanged: (value) => settings.useBogenzeit = value,
          ),
          if (settings.useBogenzeit)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _latitude,
                      onChanged: _latitudeChanged,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.latitude,
                        errorText: _latitudeInvalid ? l10n.latitudeRange : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _longitude,
                      onChanged: _longitudeChanged,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.longitude,
                        errorText: _longitudeInvalid
                            ? l10n.longitudeRange
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l10n.bogenzeitFooter,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.mutedColor),
            ),
          ),
        ],
      ),
    );
  }
}
