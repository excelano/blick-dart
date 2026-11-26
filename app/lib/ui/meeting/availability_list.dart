// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:blick_core/blick_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../summary/summary_theme.dart';

const _availabilityColors = {
  Availability.free: Color(0xFF34C759),
  Availability.workingElsewhere: Color(0xFF30B0C7),
  Availability.tentative: Color(0xFFFFCC00),
  Availability.busy: Color(0xFFFF3B30),
  Availability.away: Color(0xFFAF52DE),
  Availability.unknown: Color(0xFF8E8E93),
};

String availabilityLabel(AppLocalizations l10n, Availability availability) =>
    switch (availability) {
      Availability.free => l10n.availabilityFree,
      Availability.tentative => l10n.availabilityTentative,
      Availability.busy => l10n.availabilityBusy,
      Availability.away => l10n.availabilityAway,
      Availability.workingElsewhere => l10n.availabilityWorkingElsewhere,
      Availability.unknown => l10n.availabilityNoInformation,
    };

/// The user and each attendee with their availability over [start] to [end],
/// read from [schedules] keyed by lowercased address.
class AvailabilityList extends StatelessWidget {
  const AvailabilityList({
    super.key,
    required this.currentUserMail,
    required this.attendees,
    required this.schedules,
    required this.start,
    required this.end,
    required this.onFindTime,
    this.isLoading = false,
    this.failed = false,
    this.noOpening = false,
  });

  final String currentUserMail;
  final List<String> attendees;
  final Map<String, FreeBusy> schedules;
  final DateTime start;
  final DateTime end;
  final bool isLoading;
  final bool failed;
  final bool noOpening;
  final VoidCallback onFindTime;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (isLoading && schedules.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (failed) {
      return Text(
        l10n.availabilityLoadFailed,
        style: const TextStyle(color: Brand.warning),
      );
    }
    final me = currentUserMail.toLowerCase();
    final everyone = [
      if (me.isNotEmpty) currentUserMail,
      ...attendees.where((address) => address.toLowerCase() != me),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final address in everyone)
          _AvailabilityRow(
            name: address.toLowerCase() == me ? l10n.you : address,
            availability:
                schedules[address.toLowerCase()]?.availabilityBetween(
                  start,
                  end,
                ) ??
                Availability.unknown,
          ),
        const SizedBox(height: 4),
        TextButton(onPressed: onFindTime, child: Text(l10n.findCommonTime)),
        if (noOpening)
          Text(
            l10n.noCommonOpening,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.mutedColor),
          ),
      ],
    );
  }
}

class _AvailabilityRow extends StatelessWidget {
  const _AvailabilityRow({required this.name, required this.availability});

  final String name;
  final Availability availability;

  @override
  Widget build(BuildContext context) {
    final label = availabilityLabel(AppLocalizations.of(context), availability);
    return Semantics(
      label: '$name, $label',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _availabilityColors[availability],
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
            Text(label, style: TextStyle(color: context.mutedColor)),
          ],
        ),
      ),
    );
  }
}
